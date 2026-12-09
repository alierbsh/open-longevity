import Foundation

/// Healthspan inputs per calendar day, and the reading on a given day.
extension Healthspan {
    /// Longest window of daily inputs (days).
    public static let windowDays = 180
    /// Usable days of history needed before the direction (30 days against 180) is looked at.
    public static let directionHistory = 180 + 7
    static let strengthActivities: Set<String> = ["TraditionalStrengthTraining", "FunctionalStrengthTraining"]
    /// Minutes per sample are capped (gaps do not count as activity).
    static let sampleMinutesCap = 10.0
    static let moderateShare = 0.4, vigorousShare = 0.6
    static let validHours = 10

    /// Daily inputs. `anchor` and `hrMax` set heart-rate reserve; `dayRHR` fills days without Health's
    /// resting heart rate.
    public static func daily(_ raw: RawData, nights n: Nights.Result, anchor: [Double?], hrMax: Double,
                             dayRHR: [Double?]) -> [DailyInputs] {
        let core = dailyCore(raw, sleepMinutes: n.main.map { $0?.tst }, anchor: anchor, hrMax: hrMax, dayRHR: dayRHR,
                             anyWorkouts: !raw.workouts.isEmpty, anyHeartRate: !raw.heartRate.isEmpty)
        return withOnsetSpread(core.map { $0! }, onsets: n.main.map { $0?.onset }, boundary: n.boundary)
    }

    /// Sleep-onset spread over the last 7 nights, filled into every day.
    public static func withOnsetSpread(_ daily: [DailyInputs], onsets: [Int?], boundary: Double) -> [DailyInputs] {
        let minutes = Sleep.onsetMinutes(onsets, boundaryHour: boundary)
        let spread = onsets.contains { $0 != nil } ? Sleep.onsetSpread(minutes, days: 7) : [Double?](repeating: nil, count: daily.count)
        return daily.indices.map { d in
            var x = daily[d]
            x.onsetSD7 = d < spread.count ? spread[d] : nil
            return x
        }
    }

    /// Daily inputs without the onset spread for the days in `only` (all when nil); the others are nil.
    static func dailyCore(_ raw: RawData, sleepMinutes: [Double?], anchor: [Double?], hrMax: Double, dayRHR: [Double?],
                          anyWorkouts: Bool, anyHeartRate: Bool, only: Set<Int>? = nil) -> [DailyInputs?] {
        let days = raw.days
        let hr = raw.heartRate
        let ts = hr.map(\.time)
        let cday = ts.map { raw.day(of: $0) }
        let inRange = { (d: Int) in d >= 0 && d < days }

        // A day counts when heart rate was recorded in at least 10 different hours.
        var hours = [Set<Int>](repeating: [], count: days)
        for k in hr.indices where inRange(cday[k]) {
            hours[cday[k]].insert(((ts[k] % 86_400) + 86_400) % 86_400 / 3600)
        }
        let valid = hours.map { $0.count >= validHours }

        let hasWorkouts = anyWorkouts
        var mpa = [Double](repeating: 0, count: days), vigorous = [Double](repeating: 0, count: days)
        var inCount = [Int](repeating: 0, count: days)
        let inWorkout = Summaries.inWorkout(raw)
        for k in hr.indices where inWorkout[k] {
            let d = cday[k]
            guard inRange(d) else { continue }
            inCount[d] += 1
            guard let rest = anchor[d] else { continue }
            let x = (hr[k].bpm - rest) / (hrMax - rest)
            let next = k + 1 < ts.count ? ts[k + 1] : ts[k] + 60
            let minutes = min(max(Double(next - ts[k]) / 60, 0), sampleMinutesCap)
            if x >= moderateShare && x < vigorousShare { mpa[d] += minutes } else if x >= vigorousShare { vigorous[d] += minutes }
        }
        // Where the stored workout heart rate is sparse (old exports, under one sample a minute),
        // vigorous minutes come from Apple's zone durations instead.
        var duration = [Double?](repeating: nil, count: days), zones = [Double?](repeating: nil, count: days)
        var strength = [Double](repeating: 0, count: days)
        for w in raw.workouts {
            let d = raw.day(of: w.start)
            guard inRange(d) else { continue }
            duration[d] = (duration[d] ?? 0) + (w.minutes ?? 0)
            if let z = zoneMinutes(w.zones) { zones[d] = (zones[d] ?? 0) + z }
            if strengthActivities.contains(w.activity), let m = w.minutes { strength[d] += m }
        }
        let vpa: [Double] = (0..<days).map { d in
            guard inCount[d] > 0, let total = duration[d], let z = zones[d] else { return vigorous[d] }
            return Double(inCount[d]) / total < 1 ? z : vigorous[d]
        }

        func byDay(_ values: [RawData.Value], _ reduce: ([Double]) -> Double?) -> [Double?] {
            var g = [[Double]](repeating: [], count: days)
            for s in values where inRange(raw.day(of: s.time)) { g[raw.day(of: s.time)].append(s.value) }
            return g.map { $0.isEmpty ? nil : reduce($0) }
        }
        let rhr = byDay(raw.restingHeartRate) { Stats.mean($0) }
        let vo2 = byDay(raw.vo2Max) { Stats.mean($0) }
        let kg = byDay(raw.bodyMass) { Stats.median($0) }

        return (0..<days).map { d -> DailyInputs? in
            guard only?.contains(d) ?? true else { return nil }
            return DailyInputs(steps: d < raw.dailySteps.count ? raw.dailySteps[d] : nil,
                               mpa: hasWorkouts && anyHeartRate ? mpa[d] : nil,
                               vpa: hasWorkouts && anyHeartRate ? vpa[d] : nil,
                               strength: hasWorkouts ? strength[d] : nil,
                               sleepHours: sleepMinutes[d].map { $0 / 60 },
                               onsetSD7: nil,
                               rhr: rhr[d] ?? dayRHR[d],
                               vo2: vo2[d], kg: kg[d], valid: valid[d])
        }
    }

    /// Minutes in zones 2-5 from Apple's zone string ("name:min|name:min|..."), when it has five parts.
    static func zoneMinutes(_ s: String?) -> Double? {
        guard let parts = s?.split(separator: "|", omittingEmptySubsequences: false), parts.count >= 5 else { return nil }
        var total = 0.0
        for p in parts[1..<5] {
            guard let i = p.lastIndex(of: ":"), let v = Double(p[p.index(after: i)...]) else { return nil }
            total += v
        }
        return total
    }

    public enum Trend: String, Sendable, Codable {
        case better, worse
    }

    public struct Direction: Sendable, Codable {
        public let trend: Trend
        /// 30-day reading minus 180-day reading (years; above zero is worse).
        public let difference: Double
        /// The input whose years moved most.
        public let input: Input?
    }

    /// The 30-day reading must differ from the 180-day one by more than this many bootstrap standard errors.
    public static let directionZ = 2.0
    static let directionBoots = 100
    static let directionSeed: UInt64 = 7

    public struct Reading: Sendable, Codable {
        public let assessment: Assessment
        /// Days up to the reading with valid heart-rate coverage or a main night.
        public let historyDays: Int
        /// Window the inputs were averaged over (nil while calibrating).
        public let windowDays: Int?
        /// Shown only with at least 187 days of history.
        public let direction: Direction?
        /// No weight was ever written: a population default was used (and the interval widened).
        public let kgDefault: Bool
        /// The published curves start at 40: below that the reading is extrapolated.
        public let ageExtrapolated: Bool
        /// The window's inputs the reading rests on (nil while calibrating).
        public let inputs: Inputs?
        /// Habit changes worth naming ("What could I change"); empty while there is no number.
        public let suggestions: [Suggestion]
    }

    /// The reading on day `end`: window of up to 180 days, interval widened while history is short.
    public static func reading(_ daily: [DailyInputs], end: Int, age: Double, female: Bool, direction: Bool = true) -> Reading {
        let history = daily[0...end].filter { $0.valid || $0.sleepHours != nil }.count
        guard historyRule(days: history) != nil else {
            let calibrating = Assessment(state: .calibrating, value: nil, low: nil, high: nil, contributions: [:], missing: [], early: false)
            return Reading(assessment: calibrating, historyDays: history, windowDays: nil, direction: nil, kgDefault: false,
                           ageExtrapolated: age < 40, inputs: nil, suggestions: [])
        }
        let w = min(windowDays, history)
        let inputs = window(daily, end: end, window: w, female: female)
        let a = assess(inputs, age: age, female: female, historyDays: history)
        let d = direction && history >= directionHistory ? Self.direction(daily, end: end, age: age, female: female) : nil
        return Reading(assessment: a, historyDays: history, windowDays: w, direction: d, kgDefault: inputs.kgDefault,
                       ageExtrapolated: age < 40, inputs: inputs,
                       suggestions: a.value == nil ? [] : suggestions(inputs, age: age, female: female))
    }

    /// 30 days against 180, on this day and a week earlier: both differences must exceed twice the standard
    /// error from a block bootstrap of the last 30 days (5 random 7-day blocks, 100 times) and share a sign.
    static func direction(_ daily: [DailyInputs], end: Int, age: Double, female: Bool,
                          boots: Int = directionBoots, seed: UInt64 = directionSeed) -> Direction? {
        guard end - 7 - 29 >= 0 else { return nil }
        var rng = SplitMix64(seed: seed)
        var flags: [(difference: Double?, se: Double?, input: Input?)] = []
        for e in [end - 7, end] {
            func years(_ picks: [Int]?, _ w: Int) -> (perInput: [Input: Double], total: Double?) {
                let i = picks.map { window(daily, picks: $0, end: e, window: w, female: female) } ?? window(daily, end: e, window: w, female: female)
                return Healthspan.years(terms(i, age: age, female: female))
            }
            let long = years(nil, 180), short = years(nil, 30)
            var totals: [Double] = []
            for _ in 0..<boots {
                var picks: [Int] = []
                for _ in 0..<5 {
                    let a = rng.next(below: 30)
                    for j in 0..<7 { picks.append(e - 29 + (a + j) % 30) }
                }
                if let t = years(Array(picks.prefix(30)), 30).total { totals.append(t) }
            }
            var se: Double?
            if !totals.isEmpty {
                let m = Stats.mean(totals)
                se = (totals.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(totals.count)).squareRoot()
            }
            guard let s = short.total, let l = long.total else { flags.append((nil, se, nil)); continue }
            var top: Input?, biggest = -Double.infinity
            for input in Input.allCases {
                guard let a = short.perInput[input], let b = long.perInput[input], abs(a - b) > biggest else { continue }
                biggest = abs(a - b); top = input
            }
            flags.append((s - l, se, top))
        }
        let clear = flags.allSatisfy { f in
            guard let d = f.difference, let se = f.se, se > 0 else { return false }
            return abs(d) > directionZ * se
        }
        guard clear, let before = flags[0].difference, let now = flags[1].difference, (before > 0) == (now > 0) else { return nil }
        return Direction(trend: now > 0 ? .worse : .better, difference: now, input: flags[1].input)
    }
}

/// Small deterministic generator (SplitMix64) so a reading never changes between runs or app versions.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform integer in 0..<n (rejection sampling, no modulo bias).
    mutating func next(below n: Int) -> Int {
        let bound = UInt64(n), limit = UInt64.max - UInt64.max % bound
        while true {
            let x = next()
            if x < limit { return Int(x % bound) }
        }
    }
}
