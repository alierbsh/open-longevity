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

    /// Steps in the 10 minutes before each sample below 0.5: the step proxy for "still".
    static func stepProxy(_ raw: RawData, times ts: [Int]) -> [Bool]? {
        guard !raw.intradaySteps.isEmpty, let t0 = ts.first, let tLast = ts.last else { return nil }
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

    public static func compute(_ raw: RawData, nights n: Nights.Result, nightTable: [Summaries.Night?],
                               dayTable: [Summaries.Day?], age: Double, female: Bool, earliest: Int? = nil) -> Result {
        let days = raw.days
        var sedP10 = dayTable.map { $0?.sedP10 }, sedCount = dayTable.map { $0?.sedCount }
        var rhrApple = dayTable.map { $0?.rhrApple }
        if rhrApple.allSatisfy({ $0 == nil }) {
            var byDay: [Int: [Double]] = [:]
            for s in raw.restingHeartRate { byDay[raw.day(of: s.time), default: []].append(s.value) }
            rhrApple = (0..<days).map { byDay[$0].map { Stats.mean($0) } }
        }
        let peaks = raw.workouts.compactMap(\.hrMax)
        let max = Load.maxHeartRate(formula: Load.maxHeartRateTanaka(age: age), sessionPeaks: peaks)

        let hr = raw.heartRate
        let ts = hr.map(\.time), bpm = hr.map(\.bpm), motion = hr.map(\.motion)
        let inWorkout = Summaries.inWorkout(raw)

        // Samples of each waking day: from the day's wake to the next day's onset.
        var dayIndex = [Int](repeating: -1, count: hr.count)
        var anyWaking = false
        for i in 0..<days {
            guard let wake = n.main[i]?.wake, i + 1 < days, let next = n.main[i + 1]?.onset else { continue }
            anyWaking = true
            let a = Search.sorted(ts, wake, right: true), b = Search.sorted(ts, next)
            if b > a { for k in a..<b { dayIndex[k] = i } }
        }
        if !anyWaking && n.main.allSatisfy({ $0 == nil }) {
            for k in 0..<hr.count {
                let d = raw.day(of: ts[k]), hour = ((ts[k] % 86_400) + 86_400) % 86_400 / 3600
                if hour >= 7 && hour < 22 && d >= 0 && d < days { dayIndex[k] = d }
            }
        }
        let hasFlag = motion.contains(1)
        let proxy = stepProxy(raw, times: ts)
        let still: [Bool]
        let kind: StillKind
        switch (hasFlag, proxy) {
        case let (true, p?): still = motion.indices.map { motion[$0] == 1 && p[$0] }; kind = .flagAndSteps
        case (true, nil): still = motion.map { $0 == 1 }; kind = .flag
        case let (false, p?): still = p; kind = .stepsProxy
        case (false, nil): still = [Bool](repeating: false, count: hr.count); kind = .none
        }
        let awake = hr.indices.map { dayIndex[$0] >= 0 && !inWorkout[$0] }

        func perDay(_ mask: [Bool]) -> [Int: [Double]] {
            var g: [Int: [Double]] = [:]
            for k in hr.indices where mask[k] { g[dayIndex[k], default: []].append(bpm[k]) }
            return g
        }
        if !hasFlag && proxy != nil {
            let g = perDay(hr.indices.map { awake[$0] && still[$0] })
            sedP10 = (0..<days).map { g[$0].map { Stats.percentile(sorted: $0.sorted(), 10) } }
            sedCount = (0..<days).map { g[$0]?.count }
        }
        let hrMean = nightTable.map { $0?.hrMean }
        let anchorValues = anchor(rhrApple: rhrApple, sedP10: sedP10, sedCount: sedCount, hrMean: hrMean)

        let workouts = raw.workouts.map { Load.Workout(start: $0.start, end: $0.end, minutes: $0.minutes ?? .nan, hrAvg: $0.hrAvg, hrMax: $0.hrMax) }
        let load: [Load.Day]
        if hr.isEmpty || anchorValues.contains(where: { $0 == nil }) {
            load = (0..<days).map { _ in
                Load.Day(load: nil, workouts: 0, outside: 0, week: nil, bandLow: nil, bandMid: nil, bandHigh: nil, bandCount: 0,
                         label: nil, todayLow: nil, todayHigh: nil, status: .noData)
            }
        } else {
            load = Load.days(firstDay: raw.firstDay, count: days, heartRate: hr.map { Load.HeartRate(time: $0.time, bpm: $0.bpm) },
                             workouts: workouts, anchor: anchorValues.map { $0! }, hrMax: max.value, female: female)
        }

        // Post-exercise windows: 2, 3 or 4 hours after a workout by the tercile of its load.
        var tercile = [Int](repeating: 1, count: workouts.count)
        let bans: [Double?] = workouts.map { w in
            let d = raw.day(of: w.start)
            guard d >= 0, d < days, let rest = anchorValues[d], let avg = w.hrAvg, w.minutes.isFinite else { return nil }
            return w.minutes * Load.banister(min(Swift.max((avg - rest) / (max.value - rest), 0), 1), female: female)
        }
        if workouts.count >= 3, bans.contains(where: { $0 != nil }) {
            let med = Stats.median(bans.compactMap { $0 })!
            let filled = bans.map { $0 ?? med }
            let order = filled.indices.sorted { filled[$0] < filled[$1] || (filled[$0] == filled[$1] && $0 < $1) }
            var rank = [Int](repeating: 0, count: filled.count)
            for (r, i) in order.enumerated() { rank[i] = r + 1 }
            tercile = rank.map { Self.tercile(rank: $0, count: filled.count) }
        }
        let ends = workouts.map(\.end)
        let post: [Bool] = ts.map { t in
            guard !ends.isEmpty else { return false }
            let k = Search.sorted(ends, t, right: true) - 1
            guard k >= 0 else { return false }
            return Double(t - ends[k]) / 3600 < postHours[tercile[k]]
        }

        let resting = perDay(hr.indices.map { awake[$0] && (hasFlag ? motion[$0] == 1 : still[$0]) && !post[$0] })
        let dayRHR: [Double?] = (0..<days).map { d in
            guard let v = resting[d], v.count >= restingMinSamples else { return nil }
            return Stats.percentile(sorted: v.sorted(), 10)
        }

        // Strip: still samples against the usual value at that hour (median of the previous 28 days'
        // hourly medians) and the person's within-day spread.
        var strip = [Int?](repeating: nil, count: days)
        let sIdx = hr.indices.filter { awake[$0] && still[$0] && !post[$0] }
        if !sIdx.isEmpty {
            let hourOf = { (t: Int) in ((t % 86_400) + 86_400) % 86_400 / 3600 }
            var cell: [[[Double]]] = Array(repeating: Array(repeating: [], count: 24), count: days)
            for k in sIdx where dayIndex[k] < days { cell[dayIndex[k]][hourOf(ts[k])].append(bpm[k]) }
            let m: [[Double?]] = cell.map { $0.map { Stats.median($0) } }
            var expected: [[Double?]] = Array(repeating: Array(repeating: nil, count: 24), count: days)
            for d in 0..<days {
                for h in 0..<24 {
                    let prior = (Swift.max(0, d - profileDays)..<d).compactMap { m[$0][h] }
                    if prior.count >= profileMinDays { expected[d][h] = Stats.median(prior) }
                }
            }
            var residual = [Double?](repeating: nil, count: hr.count)
            var sq: [Int: [Double]] = [:]
            for k in sIdx {
                guard let e = expected[dayIndex[k]][hourOf(ts[k])] else { continue }
                residual[k] = bpm[k] - e
                sq[dayIndex[k], default: []].append((bpm[k] - e) * (bpm[k] - e))
            }
            let dsd: [Double?] = (0..<days).map { sq[$0].map { Stats.mean($0) } }
            let sd: [Double?] = (0..<days).map { d in
                let v = Stats.window(dsd, d - profileDays, d)
                return v.count >= profileMinDays ? Stats.mean(v).squareRoot() : nil
            }
            var byDay: [Int: (t: [Int], above: [Bool], ok: Bool)] = [:]
            for k in sIdx {
                let d = dayIndex[k]
                let ok = residual[k] != nil && sd[d] != nil
                let above = ok && residual[k]! >= stripK * sd[d]!
                var entry = byDay[d] ?? ([], [], false)
                entry.t.append(ts[k]); entry.above.append(above); entry.ok = entry.ok || ok
                byDay[d] = entry
            }
            for (d, entry) in byDay where entry.ok { strip[d] = episodes(entry.t, entry.above) }
        }

        let bl = Baseline.rolling(dayRHR, spec: .init(window: 28), earliest: earliest)
        let dayZ: [Double?] = (0..<days).map { d in
            guard bl[d].state != .noBaseline, let v = dayRHR[d], let c = bl[d].center, let s = bl[d].spread else { return nil }
            return (v - c) / s
        }
        let status: [Status] = (0..<days).map { d in
            dayRHR[d] == nil ? .noData : (bl[d].state != .ready ? .calibrating : (strip[d] == nil ? .partial : .full))
        }

        // Evening context: still heart rate in the 4 hours before sleep onset.
        var evening = [Double?](repeating: nil, count: days)
        for d in 0..<days {
            guard let onset = n.main[d]?.onset else { continue }
            let a = Search.sorted(ts, onset - eveningSeconds), b = Search.sorted(ts, onset)
            let v = (a..<Swift.max(a, b)).filter { motion[$0] == 1 }.map { bpm[$0] }
            if v.count >= eveningMin { evening[d] = Stats.median(v) }
        }
        let be = Baseline.rolling(evening, spec: .init(window: 28), earliest: earliest)
        let eveningZ: [Double?] = (0..<days).map { d in
            guard be[d].state != .noBaseline, let v = evening[d], let c = be[d].center, let s = be[d].spread else { return nil }
            return (v - c) / s
        }

        return Result(stillKind: kind, rhrApple: rhrApple, anchor: anchorValues, sedP10: sedP10, sedCount: sedCount, hrMax: max.value,
                      hrMaxObserved: max.observed, load: load, dayRHR: dayRHR, dayRHRZ: dayZ, stripEpisodes: strip,
                      status: status, eveningZ: eveningZ)
    }
}
