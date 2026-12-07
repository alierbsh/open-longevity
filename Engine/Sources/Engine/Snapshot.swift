import Foundation

/// Everything the screens, widgets and watch show for one day, in one Codable value. Values are
/// unrounded; formatting is the screen's job. No raw samples: only states, positions and the
/// numbers each card shows.
public struct Snapshot: Sendable, Codable {
    public struct RecoveryCard: Sendable, Codable {
        public let state: Recovery.Status
        /// Positive = better than usual, in spreads of the person's own range.
        public let value: Double?
        public let level: Int?
        public let inputs: Int
        public let inputStates: [Recovery.Input: Recovery.InputState]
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
    }

    public struct LoadCard: Sendable, Codable {
        public let state: Load.Status
        public let today: Double?
        public let week: Double?
        public let bandLow: Double?
        public let bandHigh: Double?
        /// The last 7 days against the habitual band: -1, 0 or +1.
        public let label: Int?
        public let maxHR: Double
        public let maxHRObserved: Bool
    }

    public struct DaytimeCard: Sendable, Codable {
        public let state: Daytime.Status
        public let restingHR: Double?
        public let stripEpisodes: Int?
        public let still: Daytime.StillKind
    }

    public struct MonitorCard: Sendable, Codable {
        public let state: Monitor.Status
        public let vitals: Int
        public let out: Int?
        public let flag: Bool?
        /// Vitals drifting over the last 28 days against the 90 before them.
        public let changing: [Monitor.Vital]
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
    public func snapshot(on d: Int, direction: Bool = true) -> Snapshot {
        precondition(recovery.indices.contains(d), "day \(d) is outside the pipeline's days")
        let r = recovery[d], s = sleep[d], l = daytime.load[d], m = monitor[d]
        return Snapshot(
            day: d,
            recovery: .init(state: r.status, value: r.composite, level: r.level, inputs: r.inputs, inputStates: r.state,
                            hrvWindows: r.hrv.windows, hrvNights: r.hrv.nights,
                            eveningContext: daytime.eveningZ[d].map { $0 >= Daytime.eveningContextZ }),
            sleep: .init(state: s.status, minutesAsleep: nights.main[d]?.tst, typicalMinutes: s.typical, targetMinutes: s.target,
                         balance7: s.balanceTypical, regularity14: s.sri14, onsetSpread14: s.onsetSD14, brokenNight: s.broken),
            load: .init(state: l.status, today: l.load, week: l.week, bandLow: l.bandLow, bandHigh: l.bandHigh, label: l.label,
                        maxHR: daytime.hrMax, maxHRObserved: daytime.hrMaxObserved),
            daytime: .init(state: daytime.status[d], restingHR: daytime.dayRHR[d], stripEpisodes: daytime.stripEpisodes[d],
                           still: daytime.stillKind),
            monitor: .init(state: m.status, vitals: m.vitals, out: m.outCount, flag: m.flag,
                           changing: Monitor.Vital.allCases.filter { abs(m.drift[$0] ?? 0) >= Monitor.driftZ }),
            healthspan: healthspan(on: d, direction: direction))
    }
}
