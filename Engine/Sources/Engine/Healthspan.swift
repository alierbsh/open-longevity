import Foundation

/// Healthspan v0: an additive model on published hazard ratios, years = sum(k * ln HR) / G, against
/// someone who meets the guidelines (8 000 steps, 150 min moderate activity, 40 min strength,
/// 7 h sleep, resting heart rate 60, expected VO2 max for age/sex/weight, 45 min onset spread).
/// Negative years are in the person's favour. The interval is the root-sum-square of ten
/// defensible alternative choices, widened for missing inputs, short history and a default weight.
public enum Healthspan {
    public static let g = 0.1
    /// Joint-effect factor: keeps the extreme span at or under 13.5 years for ages 20-80.
    public static let k = 0.38
    public static let minInputs = 4
    public static let historyWiden: [(days: Int, years: Double)] = [(30, 0.8), (60, 0.6), (90, 0.4), (120, 0.25), (180, 0)]

    public enum Input: String, CaseIterable, Sendable, Codable, CodingKeyRepresentable {
        case steps, activity, strength, sleep, regularity, rhr, vo2
    }

    public struct Inputs: Sendable, Codable, Equatable {
        public var steps, mpa, vpa, strength, sleepHours, onsetSD, rhr, vo2: Double?
        public var kg: Double
        public var kgDefault: Bool

        public init(steps: Double?, mpa: Double?, vpa: Double?, strength: Double?, sleepHours: Double?,
                    onsetSD: Double?, rhr: Double?, vo2: Double?, kg: Double, kgDefault: Bool) {
            self.steps = steps; self.mpa = mpa; self.vpa = vpa; self.strength = strength; self.sleepHours = sleepHours
            self.onsetSD = onsetSD; self.rhr = rhr; self.vo2 = vo2; self.kg = kg; self.kgDefault = kgDefault
        }
    }

    public enum State: String, Sendable, Codable {
        case calibrating
        case noNumber = "no_number"
        case partial
        case early
        case full
    }

    public struct Assessment: Sendable, Codable {
        public let state: State
        public let value: Double?
        public let low: Double?
        public let high: Double?
        public let contributions: [Input: Double]
        public let missing: [Input]
        public let early: Bool
    }

    // MARK: curves (ln HR, piecewise linear, flat outside the knots)

    struct Curve {
        let x: [Double]
        let y: [Double]

        init(_ x: [Double], _ hr: [Double]) {
            self.x = x
            self.y = hr.map { Foundation.log($0) }
        }

        func callAsFunction(_ v: Double) -> Double {
            if v <= x[0] { return y[0] }
            if v >= x[x.count - 1] { return y[y.count - 1] }
            var i = 1
            while x[i] < v { i += 1 }
            return y[i - 1] + (y[i] - y[i - 1]) * (v - x[i - 1]) / (x[i] - x[i - 1])
        }
    }

    static let stepsPaluch = Curve([3553, 5801, 7842, 10901], [1.0, 0.60, 0.55, 0.47])
    static let stepsSaintMaurice = Curve([2000, 4000, 8000, 12000], [1.51, 1.0, 0.49, 0.35])
    static let sleepDevice = Curve([4, 5, 6, 7], [1.44, 1.29, 1.16, 1.0])
    static let sleepSelfReport = Curve([3, 4, 5, 6, 7, 8, 9, 10, 11], [1.12, 1.08, 1.04, 1.01, 1.0, 1.04, 1.15, 1.32, 1.53])
    static let moderate = Curve([10, 47, 112, 187, 262, 337, 412, 525, 600], [1.0, 0.91, 0.84, 0.80, 0.79, 0.74, 0.74, 0.69, 0.68])
    static let vigorous = Curve([0, 37, 112, 187, 262, 337, 412, 525, 600], [1.0, 0.87, 0.81, 0.79, 0.77, 0.78, 0.73, 0.76, 0.74])
    static let vigorousDevice = Curve([2.2, 15, 53.6], [1.0, 0.82, 0.64])
    static let strengthSaturating = Curve([0, 40], [1.0, 0.83])
    static let strengthShailendra = Curve([0, 60], [1.0, 0.74])
    static let regularityBridge = Curve([30, 45, 75, 105], [0.70, 0.735, 0.80, 1.0])
    static let regularityHuang = Curve([30, 60, 90, 120], [1.0, 1.16, 1.52, 2.11])

    /// One modelling choice; `standard` is the main estimate, the rest are the alternatives.
    struct Choice {
        var g = Healthspan.g
        var steps = stepsPaluch
        var stepsFactor = 1.0
        var vpaDevice = false
        var strength = strengthSaturating
        var sleep = sleepDevice
        var huang = false
        var rhrPer10 = 1.09
        var vo2Bias = 0.0
        var vo2Cap = 49.0

        static let standard = Choice()
        static let alternatives: [Choice] = {
            var list: [Choice] = []
            func with(_ change: (inout Choice) -> Void) { var c = Choice(); change(&c); list.append(c) }
            with { $0.g = 0.085 }
            with { $0.steps = stepsSaintMaurice }
            with { $0.stepsFactor = 0.94 }
            with { $0.vpaDevice = true }
            with { $0.strength = strengthShailendra }
            with { $0.sleep = sleepSelfReport }
            with { $0.huang = true }
            with { $0.rhrPer10 = 1.16 }
            with { $0.vo2Bias = 4.5 }
            with { $0.vo2Cap = .infinity }
            return list
        }()
    }

    /// FRIEND registry equation (treadmill), mL/kg/min.
    public static func expectedVO2(age: Double, female: Bool, kg: Double) -> Double {
        79.9 - 0.39 * age - 13.7 * (female ? 1 : 0) - 0.127 * (kg * 2.20462)
    }

    /// ln HR per input relative to the reference person; missing inputs are absent.
    static func terms(_ i: Inputs, age: Double, female: Bool, _ c: Choice = .standard) -> [Input: Double] {
        var t: [Input: Double] = [:]
        if let steps = i.steps {
            let cap = age >= 60 ? 8000.0 : .infinity
            t[.steps] = c.steps(min(steps * c.stepsFactor, cap)) - c.steps(min(8000, cap))
        }
        if let mpa = i.mpa, let vpa = i.vpa {
            let v = c.vpaDevice ? vigorousDevice : vigorous
            t[.activity] = (moderate(mpa) - moderate(150)) + (v(vpa) - v(0))
        }
        if let s = i.strength { t[.strength] = c.strength(s) - c.strength(40) }
        if let h = i.sleepHours { t[.sleep] = c.sleep(h) - c.sleep(7) }
        if let sd = i.onsetSD {
            let curve = c.huang ? regularityHuang : regularityBridge
            t[.regularity] = curve(c.huang ? min(sd, 120) : sd) - curve(45)
        }
        if let rhr = i.rhr { t[.rhr] = (max(rhr, 45) - 60) / 10 * Foundation.log(c.rhrPer10) }
        if let vo2 = i.vo2 {
            let expected = expectedVO2(age: age, female: female, kg: i.kg)
            t[.vo2] = (min(vo2 + c.vo2Bias, c.vo2Cap) - min(expected, c.vo2Cap)) / 3.5 * Foundation.log(0.86)
        }
        return t
    }

    static func years(_ t: [Input: Double], g: Double = Healthspan.g) -> (perInput: [Input: Double], total: Double?) {
        let y = t.mapValues { $0 * k / g }
        return (y, y.isEmpty ? nil : Input.allCases.compactMap { y[$0] }.reduce(0, +))
    }

    /// Years at both ends of each input's plausible range, used to widen the interval when it is missing.
    public static func plausibleYears(age: Double, female: Bool, kg: Double) -> [Input: (low: Double, high: Double)] {
        let e = expectedVO2(age: age, female: female, kg: kg)
        let reference = Inputs(steps: 8000, mpa: 150, vpa: 0, strength: 40, sleepHours: 7, onsetSD: 45, rhr: 60,
                               vo2: e, kg: kg, kgDefault: false)
        func at(_ input: Input, high: Bool) -> Inputs {
            var r = reference
            switch input {
            case .steps: r.steps = high ? 11000 : 4000
            case .activity: r.mpa = high ? 300 : 0; r.vpa = high ? 75 : 0
            case .strength: r.strength = high ? 60 : 0
            case .sleep: r.sleepHours = high ? 8 : 6
            case .regularity: r.onsetSD = high ? 105 : 30
            case .rhr: r.rhr = high ? 75 : 55
            case .vo2: r.vo2 = e + (high ? 9 : -9)
            }
            return r
        }
        var out: [Input: (low: Double, high: Double)] = [:]
        for input in Input.allCases {
            let a = years(terms(at(input, high: false), age: age, female: female)).perInput[input]!
            let b = years(terms(at(input, high: true), age: age, female: female)).perInput[input]!
            out[input] = (min(a, b), max(a, b))
        }
        return out
    }

    /// Data state and extra half-width (years) from the length of usable history.
    public static func historyRule(days: Int) -> (state: State, widen: Double)? {
        guard days >= historyWiden[0].days else { return nil }
        let widen = historyWiden.last { days >= $0.days }!.years
        return (days >= 180 ? .full : .early, widen)
    }

    /// Point estimate, years per input and the model-choice interval, widened by `extraLow`/`extraHigh`.
    static func estimate(_ i: Inputs, age: Double, female: Bool, extraLow: Double, extraHigh: Double)
        -> (perInput: [Input: Double], total: Double, low: Double, high: Double) {
        let base = years(terms(i, age: age, female: female))
        let total = base.total ?? 0
        var down = extraLow * extraLow, up = extraHigh * extraHigh
        for c in Choice.alternatives {
            guard let alt = years(terms(i, age: age, female: female, c), g: c.g).total else { continue }
            let d = alt - total
            if d < 0 { down += d * d } else { up += d * d }
        }
        return (base.perInput, total, total - down.squareRoot(), total + up.squareRoot())
    }

    /// The Healthspan reading for a window of inputs and the length of usable history.
    public static func assess(_ i: Inputs, age: Double, female: Bool, historyDays: Int) -> Assessment {
        guard let rule = historyRule(days: historyDays) else {
            return Assessment(state: .calibrating, value: nil, low: nil, high: nil, contributions: [:], missing: [], early: false)
        }
        let present = terms(i, age: age, female: female)
        let missing = Input.allCases.filter { present[$0] == nil }
        let plausible = plausibleYears(age: age, female: female, kg: i.kg)
        var filled = i
        for input in missing {
            switch input {
            case .steps: filled.steps = 8000
            case .activity: filled.mpa = 150; filled.vpa = 0
            case .strength: filled.strength = 40
            case .sleep: filled.sleepHours = 7
            case .regularity: filled.onsetSD = 45
            case .rhr: filled.rhr = 60
            case .vo2: filled.vo2 = expectedVO2(age: age, female: female, kg: i.kg)
            }
        }
        var kgLow = 0.0, kgHigh = 0.0
        if i.kgDefault && !missing.contains(.vo2) {
            func vo2Years(_ kg: Double) -> Double {
                var x = i
                x.kg = kg
                return years(terms(x, age: age, female: female)).perInput[.vo2]!
            }
            let base = vo2Years(i.kg), lighter = vo2Years(i.kg - 20), heavier = vo2Years(i.kg + 20)
            kgLow = max(0, base - min(lighter, heavier))
            kgHigh = max(0, max(lighter, heavier) - base)
        }
        let extraLow = (missing.reduce(0) { $0 + pow(plausible[$1]!.low, 2) } + rule.widen * rule.widen + kgLow * kgLow).squareRoot()
        let extraHigh = (missing.reduce(0) { $0 + pow(plausible[$1]!.high, 2) } + rule.widen * rule.widen + kgHigh * kgHigh).squareRoot()
        let est = estimate(filled, age: age, female: female, extraLow: extraLow, extraHigh: extraHigh)
        let enough = missing.count <= Input.allCases.count - minInputs
        let state: State = !enough ? .noNumber : (missing.isEmpty ? rule.state : .partial)
        var contributions = est.perInput
        for input in missing { contributions[input] = nil }
        return Assessment(state: state, value: enough ? est.total : nil, low: est.low, high: est.high,
                          contributions: contributions, missing: missing, early: rule.state == .early)
    }

    // MARK: window of daily inputs

    public struct DailyInputs: Sendable, Codable, Equatable {
        public var steps, mpa, vpa, strength, sleepHours, onsetSD7, rhr, vo2, kg: Double?
        /// The day had enough heart-rate coverage to count its steps and activity.
        public var valid: Bool

        public init(steps: Double?, mpa: Double?, vpa: Double?, strength: Double?, sleepHours: Double?,
                    onsetSD7: Double?, rhr: Double?, vo2: Double?, kg: Double?, valid: Bool) {
            self.steps = steps; self.mpa = mpa; self.vpa = vpa; self.strength = strength; self.sleepHours = sleepHours
            self.onsetSD7 = onsetSD7; self.rhr = rhr; self.vo2 = vo2; self.kg = kg; self.valid = valid
        }
    }

    /// Window inputs ending on day `end` (inclusive) over `window` days. Resting heart rate leaves out
    /// today and yesterday (still provisional); VO2 max looks back at least 90 days; weight is the median
    /// of the last 30 entries, else a population default.
    public static func window(_ days: [DailyInputs], end: Int, window: Int, female: Bool) -> Inputs {
        Self.window(days, picks: Array(max(end - window + 1, 0)...end), end: end, window: window, female: female)
    }

    /// The same over a chosen list of days (may repeat; used by the block bootstrap).
    static func window(_ days: [DailyInputs], picks: [Int], end: Int, window: Int, female: Bool) -> Inputs {
        let d = picks.map { days[$0] }
        let n = Double(d.count)
        let v = d.filter(\.valid)
        let ok = Double(v.count) >= 0.5 * n && !v.isEmpty
        let perWeek = 7.0 / Double(max(v.count, 1))
        func mean(_ x: [Double]) -> Double? { x.isEmpty ? nil : Stats.mean(x) }
        func weekly(_ x: [Double]) -> Double? { x.isEmpty ? nil : x.reduce(0, +) * perWeek }
        let sleep = d.compactMap(\.sleepHours), onset = d.compactMap(\.onsetSD7), rhrAll = d.compactMap(\.rhr)
        let rhrSettled = picks.filter { $0 <= end - 2 }.compactMap { days[$0].rhr }
        let vo2 = days[max(end - max(window, 90) + 1, 0)...end].compactMap(\.vo2)
        let kgs = days[0...end].compactMap(\.kg)
        return Inputs(steps: ok ? mean(v.compactMap(\.steps)) : nil,
                      mpa: ok ? weekly(v.compactMap(\.mpa)) : nil,
                      vpa: ok ? weekly(v.compactMap(\.vpa)) : nil,
                      strength: ok ? weekly(v.compactMap(\.strength)) : nil,
                      sleepHours: Double(sleep.count) >= 0.5 * n ? mean(sleep) : nil,
                      onsetSD: Double(onset.count) >= 0.5 * n ? Stats.median(onset) : nil,
                      rhr: Double(rhrAll.count) >= 0.5 * n ? mean(rhrSettled) : nil,
                      vo2: vo2.count >= 3 ? Stats.mean(vo2) : nil,
                      kg: kgs.isEmpty ? (female ? 70 : 85) : Stats.median(Array(kgs.suffix(30)))!,
                      kgDefault: kgs.isEmpty)
    }
}
