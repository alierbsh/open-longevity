import Foundation

/// RMSSD from a beat-to-beat series as HealthKit hands it over (`HKHeartbeatSeriesQuery`): each beat's time
/// since the series start and whether a gap precedes it.
///
/// Same rule as the reference, which read the series from Health's export: an RR interval is kept if it is
/// 300–2000 ms and real; a successive difference needs two kept neighbours; a window needs at least 15
/// differences. The export has no gap flag, so the reference called an interval real when it agreed within
/// 150 ms with the instantaneous rate written next to its beat. On the device the gap flag says it directly
/// (the probe of 10 December 2026 found one in every series), and it takes that check's place.
public enum BeatSeries {
    public struct Beat: Sendable, Equatable {
        /// Seconds since the series start.
        public let time: Double
        public let precededByGap: Bool

        public init(time: Double, precededByGap: Bool) {
            self.time = time; self.precededByGap = precededByGap
        }
    }

    public struct Measurement: Sendable, Equatable {
        /// Milliseconds; nil under `minDifferences`.
        public let rmssd: Double?
        /// Milliseconds, over the kept intervals.
        public let meanRR: Double?
        public let differences: Int
        /// Share of the intervals not kept.
        public let gapShare: Double?
    }

    public static let minDifferences = 15
    static let shortestRR = 300.0, longestRR = 2000.0

    public static func measure(_ beats: [Beat]) -> Measurement {
        guard beats.count > 1 else { return Measurement(rmssd: nil, meanRR: nil, differences: 0, gapShare: nil) }
        var rr: [Double] = [], kept: [Bool] = []
        for i in 1..<beats.count {
            let r = (beats[i].time - beats[i - 1].time) * 1000
            rr.append(r)
            kept.append(!beats[i].precededByGap && r > shortestRR && r < longestRR)
        }
        var squares = 0.0, n = 0
        for i in 1..<rr.count where kept[i] && kept[i - 1] {
            let d = rr[i] - rr[i - 1]
            squares += d * d
            n += 1
        }
        let good = zip(rr, kept).filter(\.1).map(\.0)
        return Measurement(rmssd: n >= minDifferences ? (squares / Double(n)).squareRoot() : nil,
                           meanRR: good.isEmpty ? nil : good.reduce(0, +) / Double(good.count),
                           differences: n,
                           gapShare: 1 - Double(good.count) / Double(rr.count))
    }

    /// The engine's HRV window from Apple's SDNN sample (its local wall-clock start and end) and its beat series.
    public static func window(start: Int, end: Int, sdnn: Double?, beats: [Beat]) -> RawData.HRVWindow {
        let m = measure(beats)
        // A perfectly even series (a pacemaker's, say) has no successive differences: its RMSSD is 0, its log -inf.
        return RawData.HRVWindow(start: start, end: end, lnRMSSD: m.rmssd.flatMap { $0 > 0 ? Foundation.log($0) : nil },
                             hr: m.meanRR.map { 60_000 / $0 }, sdnn: sdnn)
    }
}
