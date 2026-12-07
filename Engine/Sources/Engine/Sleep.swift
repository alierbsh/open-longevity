/// Sleep v0: duration against the typical duration and the 7-hour floor, the 14-day Sleep
/// Regularity Index, the spread of sleep onset, and continuity. Stages are reported, never
/// scored, and nothing here uses heart rate.
///
/// Times are local wall-clock seconds: seconds since 1970-01-01 00:00 as if local time were UTC.
/// Day `i` is the label day starting at `firstDay + i * 86_400`.
public enum Sleep {
    public static let floorMinutes = 420.0
    public static let ceilMinutes = 540.0
    public static let typicalWindow = 90
    public static let typicalMinShow = 7
    public static let typicalMinReady = 28
    public static let balanceDays = 7
    public static let balanceMin = 5
    public static let sriDays = 14
    public static let sriMinPairs = 5
    public static let sriLookback = 3
    public static let epochMinutes = 5
    public static let onsetMin = 5
    public static let continuityWindow = 28
    public static let brokenWindow = 90
    public static let brokenMin = 28
    public static let brokenQuantile = 90.0
    public static let bedtimeDays = 14
    public static let bedtimeHalfMinutes = 30.0

    public struct Night: Sendable {
        public var onset: Int?
        public var wake: Int?
        /// Main sleep, minutes asleep.
        public var tst: Double?
        /// All sleep of the label day, naps included.
        public var tst24: Double?
        /// Wake inside the main episode, minutes.
        public var awake: Double?
        /// Length of the main episode, minutes.
        public var span: Double?

        public init(onset: Int?, wake: Int?, tst: Double?, tst24: Double?, awake: Double?, span: Double?) {
            self.onset = onset
            self.wake = wake
            self.tst = tst
            self.tst24 = tst24
            self.awake = awake
            self.span = span
        }
    }

    public struct Episode: Sendable {
        public var onset: Int
        public var wake: Int

        public init(onset: Int, wake: Int) {
            self.onset = onset
            self.wake = wake
        }
    }

    public enum TypicalState: String, Sendable {
        case noBaseline = "no_baseline"
        case calibrating
        case ready
    }

    public enum Status: String, Sendable, Codable {
        case noData = "no_data"
        case calibrating
        case partial
        case full
    }

    public struct Day: Sendable {
        public let typical: Double?
        public let typicalN: Int
        public let typicalState: TypicalState
        public let target: Double?
        public let mean7: Double?
        public let balanceTypical: Double?
        public let balanceFloor: Double?
        public let sri14: Double?
        public let sriPairs: Int
        public let onsetSD14: Double?
        public let continuityZ: Double?
        public let broken: Bool?
        /// Tonight's bedtime window as minutes after midnight.
        public let bedtimeFrom: Double?
        public let bedtimeTo: Double?
        public let status: Status
    }

    /// Asleep/awake per 5-minute epoch for each label day; a label day starts at the boundary
    /// hour of the previous calendar day. Sleep is anything inside an episode (blocks, no awakenings).
    static func stateBlocks(_ episodes: [Episode], days: Int, firstDay: Int, boundaryHour: Double) -> [[Bool]] {
        let perDay = 1440 / epochMinutes, epoch = epochMinutes * 60
        var flat = [Bool](repeating: false, count: days * perDay)
        // Whole seconds, truncated like pandas (Timedelta(hours=boundary) // 1 s).
        let t0 = firstDay - 86_400 + Int((boundaryHour * 3600).rounded(.down))
        for e in episodes {
            let a = max(Stats.floorDiv(e.onset - t0, epoch), 0)
            let b = min(Int((Double(e.wake - t0) / Double(epoch)).rounded(.up)), flat.count)
            if b > a { for j in a..<b { flat[j] = true } }
        }
        return (0..<days).map { Array(flat[($0 * perDay)..<(($0 + 1) * perDay)]) }
    }

    /// Sleep onset as whole minutes after the label boundary (unwrapped at the boundary).
    public static func onsetMinutes(_ onsets: [Int?], boundaryHour: Double) -> [Double?] {
        onsets.map { on in
            guard let on else { return nil }
            let minuteOfDay = Double(Stats.floorDiv(((on % 86_400) + 86_400) % 86_400, 60))
            return Stats.mod(minuteOfDay - boundaryHour * 60, 1440)
        }
    }

    /// Standard deviation of onset minutes over the trailing `days` nights (at least `minCount`).
    public static func onsetSpread(_ minutes: [Double?], days: Int, minCount: Int = onsetMin) -> [Double?] {
        minutes.indices.map { i in
            let v = Stats.window(minutes, i - days + 1, i + 1)
            return v.count >= minCount ? Stats.sd(v) : nil
        }
    }

    public static func days(_ nights: [Night], firstDay: Int, boundaryHour: Double, extra: [Episode] = []) -> [Day] {
        let n = nights.count
        let tst = nights.map(\.tst), tst24 = nights.map(\.tst24)

        // Regularity: each known day against the nearest earlier known day, at most 3 days back.
        let main = nights.compactMap { night -> Episode? in
            guard let on = night.onset, let wk = night.wake else { return nil }
            return Episode(onset: on, wake: wk)
        }
        let blocks = stateBlocks(main + extra, days: n, firstDay: firstDay, boundaryHour: boundaryHour)
        let known = nights.map { $0.onset != nil }
        var agree = [Double?](repeating: nil, count: n)
        for i in 0..<n where known[i] {
            for k in 1...sriLookback where i - k >= 0 && known[i - k] {
                let same = zip(blocks[i], blocks[i - k]).filter { $0 == $1 }.count
                agree[i] = Double(same) / Double(blocks[i].count)
                break
            }
        }

        let onsetMinutes = Self.onsetMinutes(nights.map(\.onset), boundaryHour: boundaryHour)

        let onsetSD14 = onsetSpread(onsetMinutes, days: sriDays)

        let share: [Double?] = nights.map { night in
            guard let awake = night.awake, let span = night.span, span > 0 else { return nil }
            return awake / span
        }
        let continuity = Baseline.rolling(share, spec: .init(window: continuityWindow))

        return (0..<n).map { i in
            let previous = Stats.window(tst, i - typicalWindow, i)
            let typical = Stats.median(previous)
            let typicalN = previous.count
            let typicalState: TypicalState = typicalN < typicalMinShow ? .noBaseline
                : (typicalN < typicalMinReady ? .calibrating : .ready)
            let target = typical.map { min(max($0, floorMinutes), ceilMinutes) }

            let last7 = Stats.window(tst24, i - balanceDays + 1, i + 1)
            let mean7 = last7.count >= balanceMin ? Stats.mean(last7) : nil

            let pairs = Stats.window(agree, i - sriDays + 1, i + 1)
            let sri = pairs.count >= sriMinPairs ? -100 + 200 * Stats.mean(pairs) : nil


            let b = continuity[i]
            var z: Double?
            if b.state != .noBaseline, let s = share[i], let c = b.center, let sp = b.spread { z = (s - c) / sp }

            let history = Stats.window(share, i - brokenWindow, i)
            var broken: Bool?
            if history.count >= brokenMin {
                let p90 = Stats.percentile(sorted: history.sorted(), brokenQuantile)
                broken = share[i].map { $0 > p90 } ?? false
            }

            let recent = Stats.window(onsetMinutes, i - bedtimeDays, i)
            let median = recent.count >= onsetMin ? Stats.median(recent) : nil
            let from = median.map { Stats.mod($0 - bedtimeHalfMinutes + boundaryHour * 60, 1440) }
            let to = median.map { Stats.mod($0 + bedtimeHalfMinutes + boundaryHour * 60, 1440) }

            let status: Status = tst[i] == nil ? .noData
                : (typicalState != .ready ? .calibrating : (sri == nil ? .partial : .full))
            return Day(typical: typical, typicalN: typicalN, typicalState: typicalState, target: target, mean7: mean7,
                       balanceTypical: mean7.flatMap { m in typical.map { m - $0 } },
                       balanceFloor: mean7.map { $0 - floorMinutes }, sri14: sri, sriPairs: pairs.count,
                       onsetSD14: onsetSD14[i], continuityZ: z, broken: broken, bedtimeFrom: from, bedtimeTo: to, status: status)
        }
    }
}
