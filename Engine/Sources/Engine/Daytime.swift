import Foundation

/// The waking day: which samples count as still, the resting anchor used for heart-rate reserve,
/// the daily load, the daytime resting value and the heart-rate strip (runs of still samples above
/// the person's usual value at that hour). No "stress" number is produced.
public enum Daytime {
    public static let restingMinSamples = 20
    public static let stripK = 1.5
    public static let profileDays = 28
    public static let profileMinDays = 10
    public static let maxGapSeconds = 12 * 60
    public static let minRun = 3
    public static let minSpanSeconds = 10 * 60
    /// After a workout in the low / middle / high third of the person's session loads.
    public static let postHours = [2.0, 3.0, 4.0]
    static let anchorWindow = 30
    static let anchorMinDays = 5
    static let sedMin = 20
    public static let eveningSeconds = 4 * 3600
    public static let eveningMin = 8

    public enum StillKind: String, Sendable, Codable {
        case flagAndSteps = "flag_and_steps"
        case flag
        case stepsProxy = "steps_proxy"
        case none
    }

    public enum Status: String, Sendable, Codable {
        case noData = "no_data"
        case calibrating
        case partial
        case full
    }

    public struct Result: Sendable {
        public var stillKind: StillKind
        /// Health's resting heart rate per day as used for the anchor (by calendar day when there are no nights).
        public var rhrApple: [Double?]
        public var anchor: [Double?]
        public var sedP10: [Double?]
        public var sedCount: [Int?]
        public var hrMax: Double
        public var hrMaxObserved: Bool
        public var load: [Load.Day]
        public var dayRHR: [Double?]
        public var dayRHRZ: [Double?]
        public var stripEpisodes: [Int?]
        public var status: [Status]
        public var eveningZ: [Double?]
        /// Each day's part (its hourly still heart rate feeds the day's chart).
        public var parts: [Part?] = []
    }

    /// A day's still heart rate hour by hour against the usual value at that hour: what the strip reads.
    public struct Hours: Sendable, Codable, Equatable {
        /// Median of the previous 28 days' medians at each hour (at least 10 days), 24 values.
        public let usual: [Double?]
        /// The person's within-day spread; the band is usual ± `stripK` spreads.
        public let spread: Double?
        /// The day's own median still heart rate per hour, 24 values.
        public let today: [Double?]
    }

    public static func hours(_ parts: [Part?], day d: Int) -> Hours? {
        guard parts.indices.contains(d) else { return nil }
        let lo = Swift.max(0, d - profileDays)
        let usual: [Double?] = (0..<24).map { h in
            let prior = (lo..<d).compactMap { parts[$0]?.hourMedians[h] }
            return prior.count >= profileMinDays ? Stats.median(prior) : nil
        }
        let squares = (lo..<d).compactMap { parts[$0]?.squaredResidual }
        let spread = squares.count >= profileMinDays ? Stats.mean(squares).squareRoot() : nil
        let today = parts[d]?.hourMedians ?? [Double?](repeating: nil, count: 24)
        return Hours(usual: usual, spread: spread, today: today)
    }

    /// What the whole history decides once. The batch engine works these out from all the data;
    /// the day ledger keeps them fixed while it fills day by day.
    public struct Globals: Sendable, Codable, Equatable {
        public var hrMax: Double
        public var hrMaxObserved: Bool
        /// Some heart-rate samples carry the motion flag.
        public var hasFlag: Bool
        /// Step records exist: the step proxy for "still" is available.
        public var hasSteps: Bool
        /// The step proxy counts steps per minute from this time (only its phase matters).
        public var gridOrigin: Int
        /// Workout loads at the top of the low and of the middle third; nil: every workout counts as middle.
        public var tercileEdges: [Double]?
        /// Load given to a workout without heart rate when it is placed in a third.
        public var banMedian: Double?
        /// No main sleep anywhere: the waking day is taken as 07:00-22:00.
        public var noNights: Bool
        /// Health's resting value is read by calendar day (no main-night day carries one).
        public var calendarRHR: Bool
        public var anyHeartRate: Bool
        public var anyWorkouts: Bool

        public var stillKind: StillKind {
            switch (hasFlag, hasSteps) {
            case (true, true): return .flagAndSteps
            case (true, false): return .flag
            case (false, true): return .stepsProxy
            case (false, false): return .none
            }
        }
    }

    /// The anchor-free part of a day: still daytime heart rate (rebuilt from the step proxy when
    /// there is no motion flag) and Health's resting value.
    public struct Rest: Sendable, Codable, Equatable {
        public var sedP10: Double?
        public var sedCount: Int?
        public var rhrApple: Double?
    }

    /// One day of the waking-day computation, as the day ledger stores it.
    public struct Part: Sendable, Codable, Equatable {
        public var load: Load.Parts?
        /// Load of each workout that started this day (to place workouts in thirds).
        public var workoutLoads: [Double?]
        public var restingHR: Double?
        /// Median still heart rate per hour: the usual-value profile of the following days.
        public var hourMedians: [Double?]
        /// Mean squared distance from the usual value at that hour: the spread of the following days.
        public var squaredResidual: Double?
        public var stripEpisodes: Int?
        /// Median still heart rate in the 4 hours before the night's onset.
        public var evening: Double?
    }

    /// Median over the 30 days ending `lag` days back, with at least 5 values.
    static func trail(_ s: [Double?], lag: Int) -> [Double?] {
        s.indices.map { i in
            let v = Stats.window(s, i - lag - anchorWindow + 1, i - lag + 1)
            return v.count >= anchorMinDays ? Stats.median(v) : nil
        }
    }

    /// Health's resting heart rate (lag 2: today and yesterday are provisional), else the daytime value
    /// rebuilt from still samples, else sleeping heart rate; carried forward and backward.
    static func anchor(rhrApple: [Double?], sedP10: [Double?], sedCount: [Int?], hrMean: [Double?]) -> [Double?] {
        let a = trail(rhrApple, lag: 2)
        let r = trail(sedP10.indices.map { (sedCount[$0] ?? 0) >= sedMin ? sedP10[$0] : nil }, lag: 1)
        let s = trail(hrMean, lag: 1)
        var out = a.indices.map { a[$0] ?? r[$0] ?? s[$0] }
        var last: Double?
        for i in out.indices { if let v = out[i] { last = v } else { out[i] = last } }
        var next: Double?
        for i in out.indices.reversed() { if let v = out[i] { next = v } else { out[i] = next } }
        return out
    }

    /// Steps in the 10 minutes before each sample below 0.5: the step proxy for "still". The minute
    /// grid keeps the phase of `origin`.
    static func stepProxy(_ raw: RawData, times ts: [Int], origin: Int) -> [Bool] {
        guard let first = ts.first, let tLast = ts.last else { return [] }
        let t0 = origin + Stats.floorDiv(first - origin, 60) * 60
        let n = Stats.floorDiv(tLast - t0, 60) + 2
        var g = [Double](repeating: 0, count: n + 1)
        for rec in raw.intradaySteps {
            var a = Stats.floorDiv(rec.start - t0, 60), b = Stats.floorDiv(rec.end - t0, 60)
            if b < 0 || a >= n { continue }
            a = max(a, 0)
            b = min(max(b, a), n - 1)
            let share = rec.value / Double(b - a + 1)
            for j in a...b { g[j] += share }
        }
        var cum = [0.0]
        cum.reserveCapacity(g.count + 1)
        for v in g { cum.append(cum[cum.count - 1] + v) }
        return ts.map { t in
            let i = min(max(Stats.floorDiv(t - t0, 60) + 1, 0), cum.count - 1)
            let j = min(max(i - 10, 0), cum.count - 1)
            return cum[i] - cum[j] < 0.5
        }
    }

    /// Third of a rank among `count` (1-based, ties broken by order): a rank exactly on an edge
    /// goes to the lower third.
    static func tercile(rank r: Int, count n: Int) -> Int {
        3 * (r - 1) <= n - 1 ? 0 : (3 * (r - 1) <= 2 * (n - 1) ? 1 : 2)
    }

    /// Loads at the top of the low and the middle third of all workout loads (missing ones count
    /// as the median), and that median.
    static func tercileEdges(_ loads: [Double?]) -> (edges: [Double]?, median: Double?) {
        guard loads.count >= 3, let med = Stats.median(loads.compactMap { $0 }) else { return (nil, nil) }
        let sorted = loads.map { $0 ?? med }.sorted()
        let n = sorted.count
        let low = (0..<n).last { tercile(rank: $0 + 1, count: n) == 0 }!
        let mid = (0..<n).last { tercile(rank: $0 + 1, count: n) <= 1 }!
        return ([sorted[low], sorted[mid]], med)
    }

    static func third(_ load: Double?, _ g: Globals) -> Int {
        guard let e = g.tercileEdges, let v = load ?? g.banMedian else { return 1 }
        return v <= e[0] ? 0 : (v <= e[1] ? 1 : 2)
    }

    /// Runs of consecutive still samples all above the threshold (gaps of at most 12 minutes,
    /// at least 3 samples and 10 minutes).
    static func episodes(_ t: [Int], _ above: [Bool]) -> Int {
        var count = 0, i = 0
        while i < t.count {
            if !above[i] { i += 1; continue }
            var j = i
            while j + 1 < t.count && above[j + 1] && t[j + 1] - t[j] <= maxGapSeconds { j += 1 }
            if j - i + 1 >= minRun && t[j] - t[i] >= minSpanSeconds { count += 1 }
            i = j + 1
        }
        return count
    }

    static func workoutLoad(_ w: RawData.WorkoutRecord, anchor: Double?, hrMax: Double, female: Bool) -> Double? {
        guard let rest = anchor, let avg = w.hrAvg, let minutes = w.minutes, minutes.isFinite else { return nil }
        return minutes * Load.banister(min(Swift.max((avg - rest) / (hrMax - rest), 0), 1), female: female)
    }

    /// Heart-rate samples of a stretch of raw data, sorted out once: waking day, workout, still.
    struct Samples {
        let ts: [Int], bpm: [Double], motion: [Int]
        let dayIndex: [Int]
        let inWorkout: [Bool]
        let still: [Bool]
        var awake: [Bool] { ts.indices.map { dayIndex[$0] >= 0 && !inWorkout[$0] } }

        /// `openEnd`: the last day is today and still going: its samples run from the wake to the end of the
        /// data (the batch engine, like the reference, waits for the next night's onset).
        init(_ raw: RawData, nights n: Nights.Result, globals g: Globals, openEnd: Bool = false) {
            let hr = raw.heartRate
            ts = hr.map(\.time); bpm = hr.map(\.bpm); motion = hr.map(\.motion)
            inWorkout = Summaries.inWorkout(raw)
            // Samples of each waking day: from the day's wake to the next day's onset.
            var index = [Int](repeating: -1, count: hr.count)
            for i in 0..<raw.days {
                guard let wake = n.main[i]?.wake, i + 1 < raw.days, let next = n.main[i + 1]?.onset else { continue }
                let a = Search.sorted(ts, wake, right: true), b = Search.sorted(ts, next)
                if b > a { for k in a..<b { index[k] = i } }
            }
            let last = raw.days - 1
            if openEnd, last >= 0, last < n.main.count, let wake = n.main[last]?.wake,
               last + 1 >= n.main.count || n.main[last + 1]?.onset == nil {
                for k in Search.sorted(ts, wake, right: true)..<hr.count where index[k] == -1 { index[k] = last }
            }
            if g.noNights {
                for k in 0..<hr.count {
                    let d = raw.day(of: ts[k]), hour = ((ts[k] % 86_400) + 86_400) % 86_400 / 3600
                    if hour >= 7 && hour < 22 && d >= 0 && d < raw.days { index[k] = d }
                }
            }
            dayIndex = index
            let times = ts, flags = motion
            let proxy = g.hasSteps ? Daytime.stepProxy(raw, times: times, origin: g.gridOrigin) : nil
            switch (g.hasFlag, proxy) {
            case let (true, p?): still = flags.indices.map { flags[$0] == 1 && p[$0] }
            case (true, nil): still = flags.map { $0 == 1 }
            case let (false, p?): still = p
            case (false, nil): still = [Bool](repeating: false, count: hr.count)
            }
        }
    }

    /// Globals from all the data, except the workout thirds (they need the anchor; see `thirds`).
    public static func globals(_ raw: RawData, nights n: Nights.Result, dayTable: [Summaries.Day?], age: Double) -> Globals {
        let max = Load.maxHeartRate(formula: Load.maxHeartRateTanaka(age: age), sessionPeaks: raw.workouts.compactMap(\.hrMax))
        return Globals(hrMax: max.value, hrMaxObserved: max.observed, hasFlag: raw.heartRate.contains { $0.motion == 1 },
                       hasSteps: !raw.intradaySteps.isEmpty && !raw.heartRate.isEmpty,
                       gridOrigin: raw.heartRate.first?.time ?? raw.firstDay, tercileEdges: nil, banMedian: nil,
                       noNights: n.main.allSatisfy { $0 == nil }, calendarRHR: dayTable.allSatisfy { $0?.rhrApple == nil },
                       anyHeartRate: !raw.heartRate.isEmpty, anyWorkouts: !raw.workouts.isEmpty)
    }

    /// Sets the workout thirds from the loads of all workouts.
    public static func thirds(_ g: inout Globals, _ raw: RawData, anchor: [Double?], female: Bool) {
        let loads = raw.workouts.map { w -> Double? in
            let d = raw.day(of: w.start)
            return d >= 0 && d < raw.days ? workoutLoad(w, anchor: anchor[d], hrMax: g.hrMax, female: female) : nil
        }
        (g.tercileEdges, g.banMedian) = tercileEdges(loads)
    }

    /// Still daytime heart rate and Health's resting value for the days in `only` (all when nil).
    static func rests(_ raw: RawData, samples s: Samples, dayTable: [Summaries.Day?], globals g: Globals,
                      only: Set<Int>? = nil) -> [Rest?] {
        var out: [Rest?] = (0..<raw.days).map { d in
            guard only?.contains(d) ?? true else { return nil }
            return Rest(sedP10: dayTable[d]?.sedP10, sedCount: dayTable[d]?.sedCount, rhrApple: dayTable[d]?.rhrApple)
        }
        if g.calendarRHR {
            var byDay: [Int: [Double]] = [:]
            for v in raw.restingHeartRate { byDay[raw.day(of: v.time), default: []].append(v.value) }
            for d in out.indices where out[d] != nil { out[d]!.rhrApple = byDay[d].map { Stats.mean($0) } }
        }
        if !g.hasFlag && g.hasSteps {
            let awake = s.awake
            var g0: [Int: [Double]] = [:]
            for k in s.ts.indices where awake[k] && s.still[k] { g0[s.dayIndex[k], default: []].append(s.bpm[k]) }
            for d in out.indices where out[d] != nil {
                out[d]!.sedP10 = g0[d].map { Stats.percentile(sorted: $0.sorted(), 10) }
                out[d]!.sedCount = g0[d]?.count
            }
        }
        return out
    }

    /// The waking-day parts of `days` (ascending), each with the parts of the days before it in
    /// `history` (and those computed earlier in this call) as context.
    static func parts(_ raw: RawData, samples s: Samples, nights n: Nights.Result, globals g: Globals, anchor: [Double?],
                      history: [Part?], days: [Int], female: Bool) -> [Int: Part] {
        let wanted = Set(days)
        let loads = g.anyHeartRate
            ? Load.parts(firstDay: raw.firstDay, count: raw.days, heartRate: raw.heartRate.map { Load.HeartRate(time: $0.time, bpm: $0.bpm) },
                         workouts: raw.workouts.map { Load.Workout(start: $0.start, end: $0.end, minutes: $0.minutes ?? .nan, hrAvg: $0.hrAvg, hrMax: $0.hrMax) },
                         anchor: anchor, hrMax: g.hrMax, female: female, only: wanted)
            : [Load.Parts?](repeating: nil, count: raw.days)
        var byDay: [Int: [Double?]] = [:]
        var third: [Int] = []
        for w in raw.workouts {
            let d = raw.day(of: w.start)
            let load = d >= 0 && d < raw.days ? workoutLoad(w, anchor: anchor[d], hrMax: g.hrMax, female: female) : nil
            if wanted.contains(d) { byDay[d, default: []].append(load) }
            third.append(Daytime.third(load, g))
        }
        // Post-exercise windows: 2, 3 or 4 hours after a workout by the third of its load.
        let ends = raw.workouts.map(\.end)
        let awake = s.awake
        var samplesOf: [Int: [Int]] = [:]
        for k in s.ts.indices where awake[k] && wanted.contains(s.dayIndex[k]) { samplesOf[s.dayIndex[k], default: []].append(k) }
        func post(_ k: Int) -> Bool {
            let j = Search.sorted(ends, s.ts[k], right: true) - 1
            return j >= 0 && Double(s.ts[k] - ends[j]) / 3600 < postHours[third[j]]
        }
        var hist = history
        if hist.count < raw.days { hist += [Part?](repeating: nil, count: raw.days - hist.count) }
        var out: [Int: Part] = [:]
        let hourOf = { (t: Int) in ((t % 86_400) + 86_400) % 86_400 / 3600 }
        for d in days.sorted() {
            let ks = samplesOf[d] ?? []
            let isPost = ks.map(post)
            var resting: [Double] = []
            var strip: [Int] = []
            for (i, k) in ks.enumerated() where !isPost[i] {
                if g.hasFlag ? s.motion[k] == 1 : s.still[k] { resting.append(s.bpm[k]) }
                if s.still[k] { strip.append(k) }
            }
            let restingHR = resting.count >= restingMinSamples ? Stats.percentile(sorted: resting.sorted(), 10) : nil
            // Strip: still samples against the usual value at that hour (median of the previous 28 days'
            // hourly medians) and the person's within-day spread.
            var cells = [[Double]](repeating: [], count: 24)
            for k in strip { cells[hourOf(s.ts[k])].append(s.bpm[k]) }
            let medians: [Double?] = cells.map { Stats.median($0) }
            let lo = Swift.max(0, d - profileDays)
            var squares: [Double] = []
            var residual = [Double?](repeating: nil, count: strip.count)
            for (i, k) in strip.enumerated() {
                let h = hourOf(s.ts[k])
                let prior = (lo..<d).compactMap { hist[$0]?.hourMedians[h] }
                guard prior.count >= profileMinDays, let e = Stats.median(prior) else { continue }
                residual[i] = s.bpm[k] - e
                squares.append((s.bpm[k] - e) * (s.bpm[k] - e))
            }
            let spreads = (lo..<d).compactMap { hist[$0]?.squaredResidual }
            let sd = spreads.count >= profileMinDays ? Stats.mean(spreads).squareRoot() : nil
            var episodesCount: Int?
            if let sd, residual.contains(where: { $0 != nil }) {
                episodesCount = episodes(strip.map { s.ts[$0] }, residual.map { $0.map { $0 >= stripK * sd } ?? false })
            }
            // Evening context: still heart rate in the 4 hours before sleep onset.
            var evening: Double?
            if let onset = n.main[d]?.onset {
                let a = Search.sorted(s.ts, onset - eveningSeconds), b = Search.sorted(s.ts, onset)
                let v = (a..<Swift.max(a, b)).filter { s.motion[$0] == 1 }.map { s.bpm[$0] }
                if v.count >= eveningMin { evening = Stats.median(v) }
            }
            let part = Part(load: loads[d], workoutLoads: byDay[d] ?? [], restingHR: restingHR, hourMedians: medians,
                            squaredResidual: squares.isEmpty ? nil : Stats.mean(squares), stripEpisodes: episodesCount, evening: evening)
            out[d] = part
            hist[d] = part
        }
        return out
    }

    /// Scores of the waking day from every day's rest and part.
    static func finish(rests: [Rest?], anchor: [Double?], parts: [Part?], globals g: Globals, earliest: Int?) -> Result {
        let days = parts.count
        let dayRHR = parts.map { $0?.restingHR }
        let strip = parts.map { $0?.stripEpisodes }
        let load = Load.finish(parts.map { $0?.load })
        let bl = Baseline.rolling(dayRHR, spec: .init(window: 28), earliest: earliest)
        let dayZ: [Double?] = (0..<days).map { d in
            guard bl[d].state != .noBaseline, let v = dayRHR[d], let c = bl[d].center, let s = bl[d].spread else { return nil }
            return (v - c) / s
        }
        let status: [Status] = (0..<days).map { d in
            dayRHR[d] == nil ? .noData : (bl[d].state != .ready ? .calibrating : (strip[d] == nil ? .partial : .full))
        }
        let evening = parts.map { $0?.evening }
        let be = Baseline.rolling(evening, spec: .init(window: 28), earliest: earliest)
        let eveningZ: [Double?] = (0..<days).map { d in
            guard be[d].state != .noBaseline, let v = evening[d], let c = be[d].center, let s = be[d].spread else { return nil }
            return (v - c) / s
        }
        return Result(stillKind: g.stillKind, rhrApple: rests.map { $0?.rhrApple }, anchor: anchor,
                      sedP10: rests.map { $0?.sedP10 }, sedCount: rests.map { $0?.sedCount }, hrMax: g.hrMax,
                      hrMaxObserved: g.hrMaxObserved, load: load, dayRHR: dayRHR, dayRHRZ: dayZ, stripEpisodes: strip,
                      status: status, eveningZ: eveningZ, parts: parts)
    }

    /// The batch computation over all the data.
    public static func compute(_ raw: RawData, nights n: Nights.Result, nightTable: [Summaries.Night?],
                               dayTable: [Summaries.Day?], age: Double, female: Bool, earliest: Int? = nil) -> Result {
        var g = globals(raw, nights: n, dayTable: dayTable, age: age)
        let s = Samples(raw, nights: n, globals: g)
        let r = rests(raw, samples: s, dayTable: dayTable, globals: g)
        let a = anchor(rhrApple: r.map { $0?.rhrApple }, sedP10: r.map { $0?.sedP10 }, sedCount: r.map { $0?.sedCount },
                       hrMean: nightTable.map { $0?.hrMean })
        thirds(&g, raw, anchor: a, female: female)
        let p = parts(raw, samples: s, nights: n, globals: g, anchor: a, history: [], days: Array(0..<raw.days), female: female)
        return finish(rests: r, anchor: a, parts: (0..<raw.days).map { p[$0] }, globals: g, earliest: earliest)
    }
}
