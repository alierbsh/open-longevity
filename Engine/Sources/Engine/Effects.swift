import Foundation

/// Trends: habits Health already records, seen together with the person's own next night
/// (research/12). A habit is shown only when five things hold at once: at least 20 nights with it
/// and 20 without; an adjusted model (previous night, 28-night level, weekend, last week's load);
/// a permutation test that keeps autocorrelation (circular shifts), p < 0.05; Benjamini-Hochberg
/// over every test of the person, q < 0.10; the same direction in both halves of the window.
/// The words are "seen together", never "causes".
public enum Effects {
    public enum Outcome: String, CaseIterable, Sendable, Codable {
        case recovery, sleepHR, hrv, sleepMinutes
    }

    /// Habits read from Health, about the waking day before the night (or the night itself).
    public enum Habit: String, CaseIterable, Sendable, Codable {
        case workout, hardDay, lateWorkout, lateBed, shortPreviousNight, manySteps, weekend
    }

    public static let minNights = 20
    public static let pMax = 0.05
    public static let qMax = 0.10
    public static let shifts = 500
    public static let minShift = 14
    public static let windowDays = 365
    static let minEach = 5
    static let topThird = 200.0 / 3
    static let lateBedMinutes = 60.0, lateBedDays = 28, lateBedMin = 10
    static let lateWorkoutHours = 3.0
    static let shortNightMinutes = 390.0
    static let workoutMinutes = 20.0
    static let trendDays = 28, trendMin = 14, loadDays = 7, loadMin = 5

    /// True by definition, so never an effect: a late bedtime shortens that night.
    static func definitional(_ h: Habit, _ o: Outcome) -> Bool { h == .lateBed && o == .sleepMinutes }

    /// Per label day d: the night that ends on the morning of d, and the calendar day before it.
    public struct Inputs: Sendable {
        public var firstDay: Int
        public var recovery: [Double?]
        /// Positions in the person's range as Recovery computes them (higher sleeping heart rate = higher).
        public var sleepHRZ: [Double?]
        public var hrvZ: [Double?]
        public var sleepMinutes: [Double?]
        public var onset: [Int?]
        public var onsetMinutes: [Double?]
        public var load: [Double?]
        public var steps: [Double?]
        /// A workout of at least 20 minutes started this calendar day.
        public var workoutDay: [Bool]
        /// End of the last workout that started this calendar day.
        public var lastWorkoutEnd: [Int?]

        public init(firstDay: Int, recovery: [Double?], sleepHRZ: [Double?], hrvZ: [Double?], sleepMinutes: [Double?],
                    onset: [Int?], onsetMinutes: [Double?], load: [Double?], steps: [Double?], workoutDay: [Bool],
                    lastWorkoutEnd: [Int?]) {
            self.firstDay = firstDay; self.recovery = recovery; self.sleepHRZ = sleepHRZ; self.hrvZ = hrvZ
            self.sleepMinutes = sleepMinutes; self.onset = onset; self.onsetMinutes = onsetMinutes; self.load = load
            self.steps = steps; self.workoutDay = workoutDay; self.lastWorkoutEnd = lastWorkoutEnd
        }

        public init(_ p: Pipeline, workouts: [RawData.WorkoutRecord], firstDay: Int) {
            let n = p.recovery.count
            var day = [Bool](repeating: false, count: n), end = [Int?](repeating: nil, count: n)
            for w in workouts {
                let d = Stats.floorDiv(w.start - firstDay, 86_400)
                guard d >= 0 && d < n else { continue }
                if (w.minutes ?? 0) >= Effects.workoutMinutes { day[d] = true }
                end[d] = Swift.max(end[d] ?? w.end, w.end)
            }
            let onset = p.nights.main.map { $0?.onset }
            self.init(firstDay: firstDay, recovery: p.recovery.map(\.composite), sleepHRZ: p.recovery.map { $0.z[.sleepHR] },
                      hrvZ: p.recovery.map { $0.z[.hrv] }, sleepMinutes: p.nights.main.map { $0?.tst }, onset: onset,
                      onsetMinutes: Sleep.onsetMinutes(onset, boundaryHour: p.nights.boundary), load: p.daytime.load.map(\.load),
                      steps: p.healthspanDaily.map(\.steps), workoutDay: day, lastWorkoutEnd: end)
        }

        var count: Int { recovery.count }

        /// Every outcome with higher = better, except sleep minutes (minutes).
        func outcome(_ o: Outcome) -> [Double?] {
            switch o {
            case .recovery: return recovery
            case .sleepHR: return sleepHRZ.map { $0.map { -$0 } }
            case .hrv: return hrvZ
            case .sleepMinutes: return sleepMinutes
            }
        }
    }

    public struct Result: Sendable, Codable {
        public let outcome: Outcome
        public let habit: Habit
        /// Nights with and without the habit that have the outcome.
        public let yes: Int
        public let no: Int
        public let naive: Double?
        /// The habit's coefficient in the adjusted model (spreads; minutes for sleep).
        public let adjusted: Double?
        public let modelNights: Int
        public let p: Double?
        public let q: Double?
        public let firstHalf: Double?
        public let secondHalf: Double?
        /// 95th percentile of the coefficient when the habit is shifted in time: smaller is noise.
        public let noise: Double?
        public let shown: Bool

        public var halvesAgree: Bool? {
            guard let a = firstHalf, let b = secondHalf else { return nil }
            return (a > 0) == (b > 0) && a != 0 && b != 0
        }
        public var moreYes: Int { Swift.max(0, Effects.minNights - yes) }
        public var moreNo: Int { Swift.max(0, Effects.minNights - no) }
    }

    /// Habit values per label day (1, 0, or nil where unknown); thresholds from the rows in `window`.
    static func exposures(_ i: Inputs, window: Range<Int>) -> [Habit: [Double?]] {
        let n = i.count
        func previous<T>(_ a: [T?], _ f: (T) -> Double) -> [Double?] { (0..<n).map { $0 >= 1 ? a[$0 - 1].map(f) : nil } }
        func topThird(_ a: [Double?]) -> Double? {
            let v = window.compactMap { a[$0] }
            return v.isEmpty ? nil : Stats.percentile(sorted: v.sorted(), Effects.topThird)
        }
        var x: [Habit: [Double?]] = [:]
        let workout: [Double?] = (0..<n).map { $0 >= 1 && i.workoutDay[$0 - 1] ? 1 : 0 }
        x[.workout] = workout
        let loadEdge = topThird(i.load), stepsEdge = topThird(i.steps)
        x[.hardDay] = previous(i.load) { v in loadEdge.map { v >= $0 ? 1 : 0 } ?? 0 }
        x[.manySteps] = previous(i.steps) { v in stepsEdge.map { v >= $0 ? 1 : 0 } ?? 0 }
        x[.lateBed] = (0..<n).map { d in
            guard let m = i.onsetMinutes[d] else { return nil }
            let prior = Stats.window(i.onsetMinutes, d - lateBedDays, d)
            guard prior.count >= lateBedMin, let usual = Stats.median(prior) else { return 0 }
            return m > usual + lateBedMinutes ? 1 : 0
        }
        x[.lateWorkout] = (0..<n).map { d in
            if workout[d] == 0 { return 0 }
            guard let on = i.onset[d] else { return nil }
            guard let end = i.lastWorkoutEnd[d - 1] else { return 0 }
            return Double(on - end) / 3600 < lateWorkoutHours ? 1 : 0
        }
        x[.shortPreviousNight] = previous(i.sleepMinutes) { $0 < shortNightMinutes ? 1 : 0 }
        x[.weekend] = (0..<n).map { d in
            let weekday = ((Stats.floorDiv(i.firstDay, 86_400) + d + 3) % 7 + 7) % 7    // 1970-01-01 was a Thursday; 0 = Monday
            return weekday == 5 || weekday == 6 ? 1 : 0
        }
        return x
    }

    static func naive(_ y: [Double?], _ x: [Double?], _ rows: [Int]) -> Double? {
        var a: [Double] = [], b: [Double] = []
        for d in rows {
            guard let v = y[d], let e = x[d] else { continue }
            if e == 1 { a.append(v) } else if e == 0 { b.append(v) }
        }
        return a.count >= minEach && b.count >= minEach ? Stats.mean(a) - Stats.mean(b) : nil
    }

    /// Least squares by Householder QR; nil when the design is rank-deficient.
    static func leastSquares(_ a: [[Double]], _ y: [Double]) -> [Double]? {
        let m = a.count, k = a.first?.count ?? 0
        guard m >= k, k > 0 else { return nil }
        var r = a, b = y
        for j in 0..<k {
            var norm = 0.0
            for i in j..<m { norm += r[i][j] * r[i][j] }
            norm = norm.squareRoot()
            guard norm > 1e-12 else { return nil }
            let alpha = r[j][j] > 0 ? -norm : norm
            var v = [Double](repeating: 0, count: m)
            v[j] = r[j][j] - alpha
            for i in (j + 1)..<m { v[i] = r[i][j] }
            var vv = 0.0
            for i in j..<m { vv += v[i] * v[i] }
            guard vv > 0 else { continue }
            for c in j..<k {
                var s = 0.0
                for i in j..<m { s += v[i] * r[i][c] }
                let f = 2 * s / vv
                for i in j..<m { r[i][c] -= f * v[i] }
            }
            var s = 0.0
            for i in j..<m { s += v[i] * b[i] }
            let f = 2 * s / vv
            for i in j..<m { b[i] -= f * v[i] }
        }
        var beta = [Double](repeating: 0, count: k)
        for j in stride(from: k - 1, through: 0, by: -1) {
            var s = b[j]
            for c in (j + 1)..<k { s -= r[j][c] * beta[c] }
            guard abs(r[j][j]) > 1e-12 else { return nil }
            beta[j] = s / r[j][j]
        }
        return beta
    }

    /// The habit's coefficient in y ~ habit + previous night + 28-night level + weekend + last week's load.
    struct Model {
        let y: [Double?], lag: [Double?], trend: [Double?], weekend: [Double?], load7: [Double?]

        init(_ y: [Double?], weekend: [Double?], load: [Double?]) {
            let n = y.count
            self.y = y
            lag = (0..<n).map { $0 >= 1 ? y[$0 - 1] : nil }
            trend = (0..<n).map { d in
                let v = Stats.window(y, d - trendDays, d)
                return v.count >= trendMin ? Stats.mean(v) : nil
            }
            self.weekend = weekend
            load7 = (0..<n).map { d in
                let v = Stats.window(load, d - loadDays, d)
                return v.count >= loadMin ? v.reduce(0, +) : nil
            }
        }

        func coefficient(_ x: [Double?], rows: [Int], withWeekend: Bool) -> (Double?, Int) {
            var a: [[Double]] = [], b: [Double] = []
            var ones = 0, zeros = 0
            for d in rows {
                guard let v = y[d], let e = x[d], let l = lag[d], let t = trend[d], let w = weekend[d], let s = load7[d] else { continue }
                a.append(withWeekend ? [1, e, l, t, w, s] : [1, e, l, t, s])
                b.append(v)
                if e == 1 { ones += 1 } else if e == 0 { zeros += 1 }
            }
            guard ones >= minEach && zeros >= minEach, let beta = leastSquares(a, b) else { return (nil, 0) }
            return (beta[1], b.count)
        }
    }

    /// Benjamini-Hochberg adjusted p-values (q), in the input order.
    public static func benjaminiHochberg(_ p: [Double]) -> [Double] {
        let m = p.count
        let order = p.indices.sorted { p[$0] < p[$1] || (p[$0] == p[$1] && $0 < $1) }
        var q = [Double](repeating: 1, count: m)
        var running = Double.infinity
        for (rank, i) in order.enumerated().reversed() {
            running = Swift.min(running, p[i] * Double(m) / Double(rank + 1))
            q[i] = Swift.min(running, 1)
        }
        return q
    }

    /// Every habit against every outcome over the last 365 days ending on `end`.
    public static func compute(_ i: Inputs, end: Int, shifts: Int = Effects.shifts, seed: UInt64 = 12) -> [Result] {
        let lo = Swift.max(0, end - windowDays + 1)
        let rows = Array(lo...end), n = rows.count
        let x = exposures(i, window: lo..<(end + 1))
        let half = Array(rows.prefix(n / 2)), rest = Array(rows.dropFirst(n / 2))
        var g = SplitMix64(seed: seed)
        var partial: [(Outcome, Habit, Int, Int, Double?, Double?, Int, Double?, Double?, Double?, Double?)] = []
        for o in Outcome.allCases {
            let y = i.outcome(o)
            let model = Model(y, weekend: x[.weekend]!, load: i.load)
            for h in Habit.allCases where !definitional(h, o) {
                let e = x[h]!
                var yes = 0, no = 0
                for d in rows where y[d] != nil { if e[d] == 1 { yes += 1 } else if e[d] == 0 { no += 1 } }
                let (beta, used) = model.coefficient(e, rows: rows, withWeekend: h != .weekend)
                var p: Double?, noise: Double?
                if let beta, n > 2 * minShift {
                    var null: [Double] = []
                    let values = rows.map { e[$0] }
                    for _ in 0..<shifts {
                        let k = minShift + g.next(below: n - 2 * minShift)
                        var shifted = e
                        for (j, d) in rows.enumerated() { shifted[d] = values[((j - k) % n + n) % n] }
                        if let b = model.coefficient(shifted, rows: rows, withWeekend: h != .weekend).0 { null.append(abs(b)) }
                    }
                    p = Double(null.filter { $0 >= abs(beta) }.count + 1) / Double(null.count + 1)
                    noise = null.isEmpty ? nil : Stats.percentile(sorted: null.sorted(), 95)
                }
                partial.append((o, h, yes, no, naive(y, e, rows), beta, used, p, naive(y, e, half), naive(y, e, rest), noise))
            }
        }
        let q = benjaminiHochberg(partial.map { $0.7 ?? 1 })
        return partial.enumerated().map { j, t in
            let r = Result(outcome: t.0, habit: t.1, yes: t.2, no: t.3, naive: t.4, adjusted: t.5, modelNights: t.6, p: t.7,
                           q: t.7 == nil ? nil : q[j], firstHalf: t.8, secondHalf: t.9, noise: t.10, shown: false)
            let shown = r.yes >= minNights && r.no >= minNights && (r.p ?? 1) < pMax && (r.q ?? 1) < qMax && r.halvesAgree == true
            return Result(outcome: r.outcome, habit: r.habit, yes: r.yes, no: r.no, naive: r.naive, adjusted: r.adjusted,
                          modelNights: r.modelNights, p: r.p, q: r.q, firstHalf: r.firstHalf, secondHalf: r.secondHalf,
                          noise: r.noise, shown: shown)
        }
    }
}
