import Foundation
import Engine

/// Synthetic Health-like streams: one person-day model with switches for the defects Health really
/// shows. Parameters are round, generic numbers (no real person's data). Seeded and deterministic:
/// the same seed gives the same streams on every device and app version.
///
/// Each day: a main sleep (stages, or unstaged blocks), heart rate every 4.5 minutes asleep and every
/// 5 minutes awake (30 % of waking samples active), 3-5 HRV windows a night, nightly vitals, a weekly
/// plan of strength sessions, walks and a run, resting heart rate, VO2 max after some walks and runs,
/// weight once a week. Illness days raise night heart rate, respiratory rate and temperature and lower HRV.
public struct SyntheticHealth: Sendable {
    public struct Defects: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// Sleep written as unstaged blocks shorter than 3 h with small gaps between them.
        public static let unstagedShort = Defects(rawValue: 1 << 0)
        /// A second, unstaged source writing the same nights a few minutes off.
        public static let twoSources = Defects(rawValue: 1 << 1)
        /// 0-1 HRV windows a night.
        public static let sparseHRV = Defects(rawValue: 1 << 2)
        /// One HRV window every 5 minutes asleep.
        public static let denseHRV = Defects(rawValue: 1 << 3)
        /// Heart-rate samples carry no motion context.
        public static let noFlag = Defects(rawValue: 1 << 4)
        /// No intraday step records (daily totals still written).
        public static let noSteps = Defects(rawValue: 1 << 5)
        /// The last day's resting value written early and high (+12 bpm).
        public static let rhrProvisional = Defects(rawValue: 1 << 6)
        /// Local clock jumps +1 h a third of the way in and back two thirds in.
        public static let clockChange = Defects(rawValue: 1 << 7)
        /// Workout heart rate kept every 10 minutes (old workouts).
        public static let sparseWorkoutHR = Defects(rawValue: 1 << 8)
        public static let noSleep = Defects(rawValue: 1 << 9)
        public static let noHRV = Defects(rawValue: 1 << 10)
        public static let noWorkouts = Defects(rawValue: 1 << 11)
        public static let noVO2 = Defects(rawValue: 1 << 12)
        /// No respiratory rate, SpO2 or wrist temperature.
        public static let noVitals = Defects(rawValue: 1 << 13)
        public static let noWeight = Defects(rawValue: 1 << 14)
        /// Sleep timing alternates week by week (about 23:00 one week, 01:30 the next).
        public static let shifting = Defects(rawValue: 1 << 15)
    }

    public struct Person: Sendable {
        public var restingHR = 58.0, maxHR = 190.0
        public var strengthPerWeek = 4, walksPerWeek = 3, runsPerWeek = 1
        public var strengthMinutes = 60
        public var vo2Max = 45.0
        /// Night heart rate after a run day (bpm): the one habit effect built into the model.
        public var hardDayNightHR = 1.5
        /// Workouts on fixed weekdays; when false, each day draws them at the same weekly rates.
        public var regularWeek = true
        public init() {}
    }

    /// What the generator meant, per day: for checking what the engine finds.
    public struct Truth: Sendable {
        public let onset: Int?
        public let minutesAsleep: Double?
        public let sick: Bool
    }

    public let raw: RawData
    public let truth: [Truth]

    /// 2026-01-05 00:00 local time.
    public static let defaultStart = 1_767_571_200
    public static let defaultIllness: Set<Int> = [60, 61, 62, 150, 151, 152]
    static let zoneEdges = [0.6, 0.7, 0.8, 0.9]

    public init(days: Int, seed: UInt64 = 1, start: Int = defaultStart, defects: Defects = [],
                illness: Set<Int> = defaultIllness, person: Person = Person()) {
        var g = Generator(seed: seed)
        let df = defects, restHR = person.restingHR, maxHR = person.maxHR
        var sleep: [RawData.Segment] = [], hr: [RawData.HeartRate] = [], hrv: [RawData.HRVWindow] = []
        var resp: [RawData.Value] = [], spo2: [RawData.Value] = [], wtemp: [RawData.Value] = []
        var rhr: [RawData.Value] = [], vo2: [RawData.Value] = [], kg: [RawData.Value] = []
        var workouts: [RawData.WorkoutRecord] = [], steps: [RawData.StepRecord] = []
        var dailySteps: [Double?] = [], truth: [Truth] = []

        // Times are generated in true time; the local-clock jump is applied when written.
        let shiftAt = start + (days / 3) * 86_400 + 3 * 3600, backAt = start + (2 * days / 3) * 86_400 + 4 * 3600
        func local(_ t: Double) -> Int {
            let s = Int(t.rounded(.down))
            return df.contains(.clockChange) && s >= shiftAt && s < backAt ? s + 3600 : s
        }
        var ar = 0.0, prevHard = false
        for i in 0..<days {
            let day = Double(start + i * 86_400)
            ar = 0.3 * ar + g.normal(0, 1.5)              // lag-1 of the nightly signals about 0.25
            let sick = illness.contains(i)
            let onsetMean = df.contains(.shifting) ? ((i / 7) % 2 == 0 ? 23.0 * 60 : 25.5 * 60) : 23.5 * 60
            let onset = day - 86_400 + (onsetMean + g.normal(0, 25)) * 60
            let dur = min(max(g.normal(445, 40), 300), 560)
            let wake = onset + dur * 60
            let nightHR = restHR - 4 + ar + (sick ? 6 : 0) + (prevHard ? person.hardDayNightHR : 0)
            let ln = 3.9 - 0.054 * (nightHR - (restHR - 4)) + g.normal(0, 0.12) - (sick ? 0.35 : 0)
            if df.contains(.noSleep) {
                truth.append(Truth(onset: nil, minutesAsleep: nil, sick: sick))
            } else {
                truth.append(Truth(onset: Int(onset.rounded(.down)), minutesAsleep: dur, sick: sick))
                if df.contains(.unstagedShort) {
                    var t = onset
                    while t < wake {
                        let b = min(t + g.uniform(80, 170) * 60, wake)
                        sleep.append(.init(start: local(t), end: local(b), stage: .unspecified, source: 1))
                        t = b + g.uniform(3, 12) * 60
                    }
                } else {
                    var t = onset
                    while t < wake {
                        var stage = g.choice([RawData.Stage.core, .deep, .rem, .awake], p: [0.55, 0.15, 0.24, 0.06])
                        let e = min(t + (stage == .awake ? g.uniform(3, 6) : g.uniform(10, 40)) * 60, wake)
                        if stage == .awake && (t == onset || e == wake) { stage = .core }
                        sleep.append(.init(start: local(t), end: local(e), stage: stage, source: 1))
                        t = e
                    }
                    if df.contains(.twoSources) {
                        sleep.append(.init(start: local(onset + 7 * 60), end: local(wake - 5 * 60), stage: .unspecified, source: 2))
                    }
                }
            }
            // Night heart rate, HRV and vitals.
            var t = onset
            while t < wake { hr.append(.init(time: local(t), bpm: nightHR + g.normal(0, 3), motion: 0)); t += 270 }
            if !df.contains(.noHRV) {
                let n = df.contains(.sparseHRV) ? g.integer(0, 2) : (df.contains(.denseHRV) ? Int(dur / 5) : g.integer(3, 6))
                for _ in 0..<n {
                    let tm = local(onset + g.uniform(5, dur - 5) * 60)
                    let l = ln + g.normal(0, 0.3)
                    hrv.append(.init(start: tm, end: tm + 60, lnRMSSD: l, hr: nightHR + g.normal(0, 2), sdnn: Foundation.exp(l) * 1.3))
                }
            }
            if !df.contains(.noVitals) {
                for _ in 0..<40 {
                    resp.append(.init(time: local(onset + g.uniform(0, dur) * 60), value: 14.5 + 0.4 * ar / 1.5 + (sick ? 1.5 : 0) + g.normal(0, 0.6)))
                }
                for _ in 0..<10 {
                    spo2.append(.init(time: local(onset + g.uniform(0, dur) * 60), value: min(1, 0.965 + g.normal(0, 0.008) - (sick ? 0.01 : 0))))
                }
                wtemp.append(.init(time: local(onset - 300), value: g.normal(0, 0.25) + (sick ? 0.6 : 0)))
            }
            // Waking day: a sample every 5 minutes from 10 minutes after waking for 16 hours.
            t = wake + 600
            var still: [Double] = [], daySteps = 0.0
            while t < wake + 16 * 3600 {
                let secondOfDay = (Int(t) % 86_400 + 86_400) % 86_400
                let h = Double(secondOfDay / 3600) + Double((secondOfDay % 3600) / 60) / 60
                let active = g.uniform() < 0.3
                let bpm = active ? restHR + 35 + g.normal(0, 8) : restHR + 10 + 3 * Foundation.sin(2 * .pi * (h - 9) / 24) + g.normal(0, 4)
                hr.append(.init(time: local(t), bpm: bpm, motion: df.contains(.noFlag) ? 0 : (active ? 2 : 1)))
                if active {
                    let n = g.uniform(70, 150)
                    daySteps += n
                    if !df.contains(.noSteps) { steps.append(.init(start: local(t - 300), end: local(t), value: n)) }
                } else {
                    still.append(bpm)
                }
                t += 300
            }
            // Workouts: strength on 4 days, walks on 3, a run on the seventh.
            var plan: [(activity: String, minutes: Int, share: Double)] = []
            let dow = i % 7
            if !df.contains(.noWorkouts) {
                let strength = person.regularWeek ? [0, 1, 3, 4].prefix(person.strengthPerWeek).contains(dow)
                    : g.uniform() < Double(person.strengthPerWeek) / 7
                let walk = person.regularWeek ? [0, 2, 5].prefix(person.walksPerWeek).contains(dow)
                    : g.uniform() < Double(person.walksPerWeek) / 7
                let run = person.regularWeek ? [6].prefix(person.runsPerWeek).contains(dow)
                    : g.uniform() < Double(person.runsPerWeek) / 7
                if strength { plan.append(("TraditionalStrengthTraining", person.strengthMinutes, 0.30)) }
                if walk { plan.append(("Walking", 40, 0.38)) }
                if run { plan.append(("Running", 30, 0.72)) }
            }
            prevHard = false
            for (j, w) in plan.enumerated() {
                let s0 = wake + Double(3 + 4 * j) * 3600, s1 = s0 + Double(w.minutes) * 60
                let step = df.contains(.sparseWorkoutHR) ? 600.0 : 10.0
                var bpms: [Double] = []
                var tt = s0
                while tt < s1 {
                    let x = min(max(w.share + g.normal(0, 0.08), 0.05), 1.0)
                    let bpm = restHR + x * (maxHR - restHR)
                    bpms.append(bpm)
                    hr.append(.init(time: local(tt), bpm: bpm, motion: df.contains(.noFlag) ? 0 : 2))
                    tt += step
                }
                // Apple's zone durations come from full-resolution data.
                var zones = [Double](repeating: 0, count: 5)
                for _ in 0..<(w.minutes * 6) {
                    let x = min(max(w.share + g.normal(0, 0.08), 0.05), 1.0)
                    zones[Self.zoneEdges.lastIndex { x >= $0 }.map { $0 + 1 } ?? 0] += 1.0 / 6
                }
                let bounds = Self.zoneEdges.map { Int(restHR + $0 * (maxHR - restHR)) }
                var parts = [String(format: "-%d:%.1f", bounds[0], zones[0])]
                for k in 0..<4 {
                    parts.append(String(format: "%d-%@:%.1f", bounds[k], k < 3 ? String(bounds[k + 1]) : "", zones[k + 1]))
                }
                workouts.append(.init(activity: w.activity, start: local(s0), end: local(s1), minutes: Double(w.minutes),
                                      hrAvg: bpms.reduce(0, +) / Double(bpms.count), hrMax: bpms.max(), zones: parts.joined(separator: "|")))
                if w.activity == "Running" { prevHard = true }
                if w.activity != "TraditionalStrengthTraining", !df.contains(.noVO2), g.uniform() < (df.contains(.shifting) ? 0.15 : 0.6) {
                    vo2.append(.init(time: local(s1), value: person.vo2Max + g.normal(0, 0.7)))
                }
                daySteps += Double(w.minutes) * (w.activity == "TraditionalStrengthTraining" ? 5 : 110)
            }
            if still.count >= 20 {
                rhr.append(.init(time: local(wake + 15 * 3600), value: Self.percentile10(still) + 1))
            }
            if i % 7 == 0 && !df.contains(.noWeight) {
                kg.append(.init(time: local(wake + 1200), value: 80 + g.normal(0, 0.3)))
            }
            dailySteps.append(daySteps)
        }
        if df.contains(.rhrProvisional) {
            rhr.append(.init(time: start + (days - 1) * 86_400 + 10 * 3600, value: restHR + 12))
        }

        var r = RawData(firstDay: start, days: days)
        func byTime<T>(_ a: [T], _ key: (T) -> Int) -> [T] {
            a.enumerated().sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }.map(\.element)
        }
        r.sleep = byTime(sleep, \.start)
        r.heartRate = byTime(hr, \.time)
        r.hrv = byTime(hrv, \.start)
        r.respiratory = byTime(resp, \.time)
        r.spo2 = byTime(spo2, \.time)
        r.wristTemperature = byTime(wtemp, \.time)
        r.restingHeartRate = byTime(rhr, \.time)
        r.vo2Max = byTime(vo2, \.time)
        r.bodyMass = byTime(kg, \.time)
        r.dailySteps = dailySteps
        r.workouts = byTime(workouts, \.start)
        r.intradaySteps = byTime(steps, \.start)
        raw = r
        self.truth = truth
    }
}

extension SyntheticHealth {
    /// 10th percentile, linear between order statistics (as NumPy's default).
    static func percentile10(_ values: [Double]) -> Double {
        let s = values.sorted()
        let h = Double(s.count - 1) * 0.1, lo = Int(h.rounded(.down))
        return lo + 1 < s.count ? s[lo] + (h - Double(lo)) * (s[lo + 1] - s[lo]) : s[lo]
    }
}

/// SplitMix64 with the few distributions the model needs.
struct Generator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func uniform() -> Double { Double(next() >> 11) * 0x1p-53 }
    mutating func uniform(_ a: Double, _ b: Double) -> Double { a + (b - a) * uniform() }

    /// Uniform integer in a..<b.
    mutating func integer(_ a: Int, _ b: Int) -> Int {
        let n = UInt64(b - a), limit = UInt64.max - UInt64.max % n
        while true {
            let x = next()
            if x < limit { return a + Int(x % n) }
        }
    }

    /// Normal (Box-Muller).
    mutating func normal(_ mean: Double, _ sd: Double) -> Double {
        let u1 = 1 - uniform(), u2 = uniform()
        return mean + sd * (-2 * Foundation.log(u1)).squareRoot() * Foundation.cos(2 * .pi * u2)
    }

    mutating func choice<T>(_ items: [T], p: [Double]) -> T {
        var u = uniform()
        for (item, w) in zip(items, p) {
            if u < w { return item }
            u -= w
        }
        return items[items.count - 1]
    }
}

extension LiftLog {
    /// A sample person's lifting log, for the sample screens and tests: three days in rotation on the strength
    /// workouts of the last weeks, every lift climbing through its range and going up a step at the top.
    /// `days`: what the three days are called ("Push", "Pull", "Legs").
    public static func sample(workouts: [RawData.WorkoutRecord], days: [String] = ["Push", "Pull", "Legs"], weeks: Int = 10) -> LiftLog {
        var log = LiftLog()
        let plan: [[(name: String, low: Int, high: Int, start: Double, step: Double)]] = [
            [("Bench press", 5, 8, 57.5, 2.5), ("Overhead press", 5, 8, 32.5, 2.5)],
            [("Lat pulldown", 8, 12, 55, 5), ("Seated row", 8, 12, 50, 5)],
            [("Squat", 6, 10, 80, 5), ("Leg curl", 10, 15, 35, 2.5)]]
        let lifts = plan.map { day in day.map { log.lift(named: $0.name, low: $0.low, high: $0.high, sets: 3, step: $0.step) } }
        var weight = plan.map { $0.map(\.start) }
        var reps = plan.map { $0.map { [Int](repeating: $0.low, count: 3) } }
        let strength = workouts.filter { $0.activity.hasSuffix("StrengthTraining") }.sorted { $0.start < $1.start }
        guard let newest = strength.last else { return log }
        let recent = strength.filter { $0.start > newest.start - weeks * 7 * 86_400 }
        for (k, w) in recent.enumerated() {
            let d = k % plan.count
            var entries: [Entry] = []
            for i in plan[d].indices {
                let lift = lifts[d][i]
                entries.append(Entry(lift: lift.id, weight: weight[d][i], reps: reps[d][i]))
                if reps[d][i].allSatisfy({ $0 >= lift.high }) {
                    weight[d][i] += lift.step
                    reps[d][i] = [Int](repeating: lift.low, count: 3)
                } else if let low = reps[d][i].min(), let set = reps[d][i].firstIndex(of: low) {
                    // A rep more on the first of the lowest sets, the way a range fills from the front.
                    reps[d][i][set] += 1
                }
            }
            log.save(Session(id: log.nextSessionID, time: w.start + min(40 * 60, max(w.end - w.start, 0)), name: days[d % days.count],
                             entries: entries))
        }
        return log
    }
}
