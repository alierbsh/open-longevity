import Foundation

/// Load v0: heart-rate load (Banister) of workouts plus clear effort outside workouts, by calendar
/// day, read against the person's habitual week (15th-85th percentile of the previous 8 weeks).
/// Not tied to recovery. Times are local wall-clock seconds, like `Sleep`.
public enum Load {
    /// Share of heart-rate reserve from which effort outside workouts counts.
    public static let floor = 0.30
    public static let weeks = 8
    public static let bandLow = 15.0
    public static let bandHigh = 85.0
    public static let bandMin = 28
    static let lastSampleSeconds = 300
    static let maxGapSeconds = 600

    public struct HeartRate: Sendable {
        public var time: Int
        public var bpm: Double

        public init(time: Int, bpm: Double) {
            self.time = time
            self.bpm = bpm
        }
    }

    public struct Workout: Sendable {
        public var start: Int
        public var end: Int
        public var minutes: Double
        public var hrAvg: Double?
        public var hrMax: Double?

        public init(start: Int, end: Int, minutes: Double, hrAvg: Double?, hrMax: Double?) {
            self.start = start
            self.end = end
            self.minutes = minutes
            self.hrAvg = hrAvg
            self.hrMax = hrMax
        }
    }

    public enum Status: String, Sendable, Codable {
        case noData = "no_data"
        case calibrating
        case full
    }

    public struct Day: Sendable {
        public let load: Double?
        public let workouts: Double
        public let outside: Double
        /// Trailing 7-day load and the habitual band it is read against.
        public let week: Double?
        public let bandLow: Double?
        public let bandMid: Double?
        public let bandHigh: Double?
        public let bandCount: Int
        /// -1 below the band, 0 inside, +1 above.
        public let label: Int?
        /// Load today that keeps the trailing week inside the band.
        public let todayLow: Double?
        public let todayHigh: Double?
        public let status: Status
    }

    public static func maxHeartRateTanaka(age: Double) -> Double {
        208 - 0.7 * age
    }

    /// The formula value unless at least `need` sessions peaked above it; then the `need`-th
    /// highest peak. Observation only ever raises the value.
    public static func maxHeartRate(formula: Double, sessionPeaks: [Double], need: Int = 3) -> (value: Double, observed: Bool) {
        let peaks = sessionPeaks.filter { $0.isFinite }.sorted(by: >)
        if peaks.count >= need && peaks[need - 1] > formula { return (peaks[need - 1], true) }
        return (formula, false)
    }

    /// Banister intensity term x * y(x), x = share of heart-rate reserve in use.
    public static func banister(_ x: Double, female: Bool = false) -> Double {
        let c = min(max(x, 0), 1)
        return female ? c * 0.86 * exp(1.67 * c) : c * 0.64 * exp(1.92 * c)
    }

    /// One day's load before the band: what the day ledger stores.
    public struct Parts: Sendable, Codable, Equatable {
        /// Heart-rate load of the workouts that started this day.
        public var workouts: Double
        /// Load of samples outside workouts above the floor.
        public var outside: Double
        /// Heart rate was recorded this day.
        public var covered: Bool

        public init(workouts: Double, outside: Double, covered: Bool) {
            self.workouts = workouts
            self.outside = outside
            self.covered = covered
        }
    }

    /// `heartRate` sorted by time; `anchor` is the resting value for each calendar day.
    public static func days(firstDay: Int, count: Int, heartRate: [HeartRate], workouts: [Workout],
                            anchor: [Double], hrMax: Double, female: Bool = false) -> [Day] {
        finish(parts(firstDay: firstDay, count: count, heartRate: heartRate, workouts: workouts, anchor: anchor,
                     hrMax: hrMax, female: female))
    }

    /// Load components per calendar day (nil where the day has no anchor or is not in `only`).
    /// `heartRate` only needs to cover the days asked for and the first sample after them.
    public static func parts(firstDay: Int, count: Int, heartRate: [HeartRate], workouts: [Workout],
                             anchor: [Double?], hrMax: Double, female: Bool = false, only: Set<Int>? = nil) -> [Parts?] {
        func day(_ t: Int) -> Int? {
            let d = Stats.floorDiv(t - firstDay, 86_400)
            return d >= 0 && d < count && anchor[d] != nil && (only?.contains(d) ?? true) ? d : nil
        }
        let times = heartRate.map(\.time)
        func lowerBound(_ t: Int, inclusive: Bool) -> Int {
            var lo = 0, hi = times.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if inclusive ? times[mid] < t : times[mid] <= t { lo = mid + 1 } else { hi = mid }
            }
            return lo
        }
        var inWorkout = [Bool](repeating: false, count: heartRate.count)
        for w in workouts {
            let a = lowerBound(w.start, inclusive: true), b = lowerBound(w.end, inclusive: false)
            if b > a { for i in a..<b { inWorkout[i] = true } }
        }
        var out = [Parts?](repeating: nil, count: count)
        for d in 0..<count where anchor[d] != nil && (only?.contains(d) ?? true) {
            out[d] = Parts(workouts: 0, outside: 0, covered: false)
        }
        for w in workouts {
            // A workout whose length is unknown adds nothing, as in the build-up and the workout thirds (it made the
            // whole week's load not a number).
            guard let d = day(w.start), let avg = w.hrAvg, let rest = anchor[d], w.minutes.isFinite else { continue }
            let x = min(max((avg - rest) / (hrMax - rest), 0), 1)
            out[d]!.workouts += w.minutes * banister(x, female: female)
        }
        for (i, s) in heartRate.enumerated() {
            guard let d = day(s.time), let rest = anchor[d] else { continue }
            out[d]!.covered = true
            let x = (s.bpm - rest) / (hrMax - rest)
            guard !inWorkout[i], x >= floor else { continue }
            let gap = i + 1 < heartRate.count ? heartRate[i + 1].time - s.time : lastSampleSeconds
            out[d]!.outside += Double(min(gap, maxGapSeconds)) / 60 * banister(x, female: female)
        }
        return out
    }

    /// The trailing week, the habitual band and the label from each day's components.
    public static func finish(_ parts: [Parts?]) -> [Day] {
        let count = parts.count
        let covered = parts.map { $0?.covered ?? false }
        let load: [Double?] = parts.map { p in p.flatMap { $0.covered ? $0.workouts + $0.outside : nil } }
        let daily = load.map { $0 ?? 0 }
        let week: [Double?] = (0..<count).map { i in i >= 6 ? daily[(i - 6)...i].reduce(0, +) : nil }
        let past: [Double?] = (0..<count).map { i in i >= 7 ? week[i - 7] : nil }

        var bands: [(low: Double?, mid: Double?, high: Double?, n: Int)] = []
        for i in 0..<count {
            let values = Stats.window(past, i - weeks * 7 + 1, i + 1)
            if values.count >= bandMin {
                let sorted = values.sorted()
                bands.append((Stats.percentile(sorted: sorted, bandLow), Stats.median(values),
                              Stats.percentile(sorted: sorted, bandHigh), values.count))
            } else {
                bands.append((nil, nil, nil, values.count))
            }
        }

        return (0..<count).map { i in
            let band = bands[i]
            var label: Int?
            if let low = band.low, let high = band.high, let w = week[i] { label = w < low ? -1 : (w > high ? 1 : 0) }
            var todayLow: Double?, todayHigh: Double?
            if i >= 6 {
                let six = daily[(i - 6)..<i].reduce(0, +)
                todayLow = bands[i - 1].low.map { max($0 - six, 0) }
                todayHigh = bands[i - 1].high.map { max($0 - six, 0) }
            }
            let status: Status = !covered[i] ? .noData : (band.n < bandMin ? .calibrating : .full)
            return Day(load: load[i], workouts: parts[i]?.workouts ?? 0, outside: parts[i]?.outside ?? 0, week: week[i],
                       bandLow: band.low, bandMid: band.mid, bandHigh: band.high, bandCount: band.n, label: label,
                       todayLow: todayLow, todayHigh: todayHigh, status: status)
        }
    }
}

extension Load {
    /// A day's load as it built up (design B_Load, "Gün içinde nasıl birikti"): the running total at each heart-rate
    /// sample outside workouts, each workout added at its end. The same sums as `parts`, so the last value is the
    /// day's load so far.
    public static func buildUp(dayStart: Int, heartRate: [HeartRate], workouts: [Workout], anchor rest: Double, hrMax: Double,
                               female: Bool = false) -> [(time: Int, load: Double)] {
        let end = dayStart + 86_400
        guard hrMax > rest else { return [] }
        let times = heartRate.map(\.time)
        func lowerBound(_ t: Int, inclusive: Bool) -> Int {
            var lo = 0, hi = times.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if inclusive ? times[mid] < t : times[mid] <= t { lo = mid + 1 } else { hi = mid }
            }
            return lo
        }
        var inWorkout = [Bool](repeating: false, count: heartRate.count)
        for w in workouts {
            let a = lowerBound(w.start, inclusive: true), b = lowerBound(w.end, inclusive: false)
            if b > a { for i in a..<b { inWorkout[i] = true } }
        }
        var steps: [(time: Int, load: Double)] = []
        for w in workouts where w.start >= dayStart && w.start < end {
            guard let avg = w.hrAvg, w.minutes.isFinite else { continue }
            let x = min(max((avg - rest) / (hrMax - rest), 0), 1)
            steps.append((w.end, w.minutes * banister(x, female: female)))
        }
        for (i, s) in heartRate.enumerated() where s.time >= dayStart && s.time < end {
            let x = (s.bpm - rest) / (hrMax - rest)
            guard !inWorkout[i], x >= floor else { continue }
            let gap = i + 1 < heartRate.count ? heartRate[i + 1].time - s.time : lastSampleSeconds
            steps.append((s.time, Double(min(gap, maxGapSeconds)) / 60 * banister(x, female: female)))
        }
        steps.sort { $0.time < $1.time }
        var total = 0.0
        return steps.map { step in
            total += step.load
            return (step.time, total)
        }
    }
}
