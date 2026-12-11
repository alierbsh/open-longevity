import Foundation

/// Everything the screens, widgets and watch show for one day, in one Codable value. Values are
/// unrounded; formatting is the screen's job. No raw samples: only states, positions and the
/// numbers each card shows.
public struct Snapshot: Sendable, Codable {
    /// One input placed in the person's own range (values in the engine's units: HRV as ln RMSSD).
    public struct Reading: Sendable, Codable, Equatable {
        public let value: Double?
        public let low: Double?
        public let high: Double?
        public let z: Double?
        public let state: Recovery.InputState
    }

    public struct RecoveryCard: Sendable, Codable {
        public let state: Recovery.Status
        /// Positive = better than usual, in spreads of the person's own range.
        public let value: Double?
        public let level: Int?
        public let inputs: Int
        public let inputStates: [Recovery.Input: Recovery.InputState]
        public let readings: [Recovery.Input: Reading]
        /// Nights in the sleeping-heart-rate range (calibration progress: ready at 14).
        public let rangeNights: Int
        /// HRV windows and nights pooled for tonight's HRV.
        public let hrvWindows: Double
        public let hrvNights: Int
        /// Still heart rate in the 4 hours before sleep was high for the person (context line, not part of the score).
        public let eveningContext: Bool?
    }

    public struct SleepCard: Sendable, Codable {
        public let state: Sleep.Status
        public let minutesAsleep: Double?
        public let typicalMinutes: Double?
        public let targetMinutes: Double?
        /// Last 7 nights against the typical amount, minutes per night.
        public let balance7: Double?
        public let regularity14: Double?
        public let onsetSpread14: Double?
        public let brokenNight: Bool?
        /// Last night's main sleep: onset and wake, wall-clock seconds.
        public var onset: Int? = nil
        public var wake: Int? = nil
    }

    public struct LoadCard: Sendable, Codable {
        public let state: Load.Status
        public let today: Double?
        public let week: Double?
        public let bandLow: Double?
        public let bandHigh: Double?
        /// What today can add and keep the week in its usual range.
        public let todayLow: Double?
        public let todayHigh: Double?
        /// The last 7 days against the habitual band: -1, 0 or +1.
        public let label: Int?
        public let maxHR: Double
        public let maxHRObserved: Bool
        /// Each of the last 7 days' load, oldest first, ending today.
        public var recent: [Double?]? = nil
    }

    public struct DaytimeCard: Sendable, Codable {
        public let state: Daytime.Status
        public let restingHR: Double?
        public let stripEpisodes: Int?
        public let still: Daytime.StillKind
        /// The day's still heart rate hour by hour against the usual value (the day's chart).
        public var hours: Daytime.Hours? = nil
    }

    public struct MonitorCard: Sendable, Codable {
        public let state: Monitor.Status
        public let vitals: Int
        public let out: Int?
        public let flag: Bool?
        /// Vitals drifting over the last 28 days against the 90 before them.
        public let changing: [Monitor.Vital]
        /// Their drift in spreads (above zero: moving up).
        public let drift: [Monitor.Vital: Double]
        /// Vitals out of range in their bad direction tonight.
        public let outside: [Monitor.Vital]
        /// Each vital over the last 14 nights (today last): HRV as ln RMSSD, SpO₂ as a fraction.
        public var recent: [Monitor.Vital: [Double?]]? = nil
        /// Each vital's own range today.
        public var ranges: [Monitor.Vital: ClosedRange<Double>]? = nil
    }

    public let day: Int
    public let recovery: RecoveryCard
    public let sleep: SleepCard
    public let load: LoadCard
    public let daytime: DaytimeCard
    public let monitor: MonitorCard
    public let healthspan: Healthspan.Reading
}

extension Daytime {
    /// Evening still heart rate this many spreads above usual adds the context line.
    public static let eveningContextZ = 1.0
}

extension Pipeline {
    /// Nights shown in the vitals' small charts.
    public static let vitalNights = 14

    /// Each vital over the nights ending `d`, as the monitor reads them (the daytime value from the day before).
    func vitalSeries(ending d: Int) -> [Monitor.Vital: [Double?]] {
        let nights = Array((d - Self.vitalNights + 1)...d)
        func night(_ f: (Summaries.Night) -> Double?) -> [Double?] {
            nights.map { $0 >= 0 && $0 < nightTable.count ? nightTable[$0].flatMap(f) : nil }
        }
        return [.sleepHR: night { $0.hrTrim }, .hrv: night { $0.lnNorm }, .resp: night { $0.resp },
                .wtemp: night { $0.wtemp }, .spo2: night { $0.spo2 },
                .dayRHR: nights.map { $0 >= 1 && $0 - 1 < daytime.dayRHR.count ? daytime.dayRHR[$0 - 1] : nil }]
    }

    /// One day's Recovery card alone (Today's trail reads fourteen days of these three, without the rest of a snapshot).
    public func recoveryCard(on d: Int) -> Snapshot.RecoveryCard {
        precondition(recovery.indices.contains(d), "day \(d) is outside the pipeline's days")
        let r = recovery[d]
        return .init(state: r.status, value: r.composite, level: r.level, inputs: r.inputs, inputStates: r.state,
                     readings: Dictionary(uniqueKeysWithValues: Recovery.Input.allCases.map { k in
                         (k, Snapshot.Reading(value: r.values[k], low: r.usual[k]?.lowerBound, high: r.usual[k]?.upperBound,
                                              z: r.z[k], state: r.state[k] ?? .noData))
                     }),
                     rangeNights: r.n[.sleepHR] ?? 0,
                     hrvWindows: r.hrv.windows, hrvNights: r.hrv.nights,
                     eveningContext: daytime.eveningZ[d].map { $0 >= Daytime.eveningContextZ })
    }

    public func sleepCard(on d: Int) -> Snapshot.SleepCard {
        precondition(sleep.indices.contains(d), "day \(d) is outside the pipeline's days")
        let s = sleep[d]
        return .init(state: s.status, minutesAsleep: nights.main[d]?.tst, typicalMinutes: s.typical, targetMinutes: s.target,
                     balance7: s.balanceTypical, regularity14: s.sri14, onsetSpread14: s.onsetSD14, brokenNight: s.broken,
                     onset: nights.main[d]?.onset, wake: nights.main[d]?.wake)
    }

    public func loadCard(on d: Int) -> Snapshot.LoadCard {
        precondition(daytime.load.indices.contains(d), "day \(d) is outside the pipeline's days")
        let l = daytime.load[d]
        return .init(state: l.status, today: l.load, week: l.week, bandLow: l.bandLow, bandHigh: l.bandHigh,
                     todayLow: l.todayLow, todayHigh: l.todayHigh, label: l.label,
                     maxHR: daytime.hrMax, maxHRObserved: daytime.hrMaxObserved,
                     recent: (d - 6...d).map { $0 >= 0 ? daytime.load[$0].load : nil })
    }

    public func snapshot(on d: Int, direction: Bool = true) -> Snapshot {
        precondition(recovery.indices.contains(d), "day \(d) is outside the pipeline's days")
        let m = monitor[d]
        return Snapshot(
            day: d,
            recovery: recoveryCard(on: d),
            sleep: sleepCard(on: d),
            load: loadCard(on: d),
            daytime: .init(state: daytime.status[d], restingHR: daytime.dayRHR[d], stripEpisodes: daytime.stripEpisodes[d],
                           still: daytime.stillKind, hours: Daytime.hours(daytime.parts, day: d)),
            monitor: .init(state: m.status, vitals: m.vitals, out: m.outCount, flag: m.flag,
                           changing: Monitor.Vital.allCases.filter { abs(m.drift[$0] ?? 0) >= Monitor.driftZ },
                           drift: m.drift.filter { abs($0.value) >= Monitor.driftZ },
                           outside: Monitor.Vital.allCases.filter { m.out[$0] == true },
                           recent: vitalSeries(ending: d), ranges: m.range),
            healthspan: healthspan(on: d, direction: direction))
    }
}
