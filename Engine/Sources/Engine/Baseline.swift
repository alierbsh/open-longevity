/// Personal baselines. One rule for every signal: a target window ending yesterday, a minimum
/// count, and when history is short the window shrinks to what exists. Under 5 values there is
/// no position, 5-13 values are "calibrating", 14 and more are "ready".
public enum Baseline {
    public static let minShow = 5
    public static let minReady = 14
    /// Makes the SD of 20 %-winsorised normal data consistent with the plain SD.
    public static let winsorFactor20 = 1.5596

    public enum State: String, Sendable {
        case noBaseline = "no_baseline"
        case calibrating
        case ready
    }

    public struct Spec: Sendable {
        public var window: Int
        /// 1 = values up to yesterday; 2 for values that are still provisional yesterday.
        public var lag: Int

        public init(window: Int = 60, lag: Int = 1) {
            self.window = window
            self.lag = lag
        }
    }

    public struct Point: Sendable {
        public let center: Double?
        public let spread: Double?
        public let n: Int
        /// Days of history inside the window.
        public let span: Int
        public let state: State
    }

    /// Mean and SD with 20 % of each tail winsorised from 10 values on; plain mean and SD below.
    public static func centerSpread<S: Sequence>(_ values: S) -> (center: Double?, spread: Double?, n: Int)
    where S.Element == Double {
        let x = values.filter { $0.isFinite }
        guard !x.isEmpty else { return (nil, nil, 0) }
        if x.count >= 10 {
            let sorted = x.sorted()
            let lo = Stats.percentile(sorted: sorted, 20)
            let hi = Stats.percentile(sorted: sorted, 80)
            let clipped = x.map { min(max($0, lo), hi) }
            return (Stats.mean(clipped), Stats.sd(clipped).map { winsorFactor20 * $0 }, x.count)
        }
        return (Stats.mean(x), Stats.sd(x), x.count)
    }

    /// Rolling baseline for a daily series (nil = no value that day). `earliest` is the index of
    /// the first day the person allowed history for; earlier values are ignored.
    public static func rolling(_ series: [Double?], spec: Spec = Spec(), earliest: Int? = nil) -> [Point] {
        let values = series.map { $0 ?? .nan }
        let first = values.firstIndex(where: { $0.isFinite }) ?? 0
        let floor = earliest ?? 0
        return values.indices.map { i in
            let hi = i - spec.lag + 1
            let lo = max(hi - spec.window, floor, 0)
            guard hi > lo else { return Point(center: nil, spread: nil, n: 0, span: 0, state: .noBaseline) }
            let (center, spread, n) = centerSpread(values[lo..<hi])
            let state: State = n < minShow ? .noBaseline : (n < minReady ? .calibrating : .ready)
            return Point(center: center, spread: spread, n: n, span: n > 0 ? hi - max(lo, first) : 0, state: state)
        }
    }
}
