import Foundation

/// Sleep episodes and nights from sleep segments. Segments chain into one episode while the
/// unrecorded gap between them is at most 60 minutes; an episode is never cut at a clock time.
/// Each episode gets a label day (normally the wake date) from a boundary opposite to the person's
/// usual mid-sleep. The longest episode of a label day is the main sleep if it holds at least
/// 180 minutes of sleep; the others are extra sleep. With several sources, one source per night:
/// the one with stages and the most sleep.
public enum Nights {
    public static let gapMinutes = 60.0
    public static let mainMinutes = 180.0
    public static let fallbackBoundary = 15.0

    public struct Episode: Sendable, Codable, Equatable {
        public var onset, wake: Int
        public var tst: Double
        public var span: Double
        public var awake: Double
        public var staged: Bool
        public var source: Int
        public var label: Int
    }

    public struct Result: Sendable {
        /// Main sleep per calendar day (nil = unknown night).
        public var main: [Episode?]
        public var tst24: [Double?]
        public var nExtra: [Int?]
        /// Every other episode, sorted by onset.
        public var extra: [Episode]
        /// Main sleep by label day, including days outside the calendar.
        public var allMain: [Int: Episode]
        public var boundary: Double
    }

    struct Raw {
        var onset, wake: Int
        var tst: Double
        var staged: Bool
        var source: Int
    }

    static func episodes(_ segments: [RawData.Segment], source: Int) -> [Raw] {
        let s = segments.filter { $0.stage != .inBed }.sorted { $0.start < $1.start }
        var out: [Raw] = []
        var current: (onset: Int, wake: Int, tst: Double, staged: Bool)?
        var maxEnd = Int.min
        func close() {
            if let c = current { out.append(Raw(onset: c.onset, wake: c.wake, tst: c.tst, staged: c.staged, source: source)) }
            current = nil
        }
        for (i, seg) in s.enumerated() {
            let gap = i == 0 ? 1e9 : Double(seg.start - maxEnd) / 60
            if gap > gapMinutes { close() }
            maxEnd = max(maxEnd, seg.end)
            guard seg.stage.asleep else { continue }
            let minutes = Double(seg.end - seg.start) / 60
            let staged = (seg.stage == .core || seg.stage == .deep || seg.stage == .rem) && minutes > 0
            if var c = current {
                c.onset = min(c.onset, seg.start); c.wake = max(c.wake, seg.end); c.tst += minutes; c.staged = c.staged || staged
                current = c
            } else {
                current = (seg.start, seg.end, minutes, staged)
            }
        }
        close()
        return out
    }

    /// Hour of day opposite to the circular mean mid-sleep of the long episodes.
    static func boundary(_ e: [Raw]) -> Double {
        let long = e.filter { $0.tst >= mainMinutes }
        guard long.count >= 7 else { return fallbackBoundary }
        var s = 0.0, c = 0.0
        for x in long {
            let mid = x.onset + (x.wake - x.onset) / 2
            let secondOfDay = ((mid % 86_400) + 86_400) % 86_400
            let hours = Double(secondOfDay / 3600) + Double((secondOfDay % 3600) / 60) / 60
            let angle = hours / 24 * 2 * Double.pi
            s += Foundation.sin(angle); c += Foundation.cos(angle)
        }
        let n = Double(long.count)
        let m = Foundation.atan2(s / n, c / n) / (2 * Double.pi) * 24
        return Stats.mod(m + 12, 24)
    }

    public static func build(_ raw: RawData, boundary fixed: Double? = nil) -> Result {
        let sources = Set(raw.sleep.map(\.source)).sorted()
        var all: [Raw] = []
        for src in sources { all += episodes(raw.sleep.filter { $0.source == src }, source: src) }
        let hour = fixed ?? boundary(all)
        let shift = hour * 3600
        var eps: [Episode] = all.map { r in
            let day = Int(((Double(r.onset - raw.firstDay) - shift) / 86_400).rounded(.down)) + 1
            let span = Double(r.wake - r.onset) / 60
            return Episode(onset: r.onset, wake: r.wake, tst: r.tst, span: span, awake: span - r.tst,
                           staged: r.staged, source: r.source, label: day)
        }
        if sources.count > 1 {
            var best: [Int: (src: Int, staged: Bool, tst: Double)] = [:]
            var cover: [Int: [Int: (staged: Bool, tst: Double)]] = [:]
            for e in eps {
                var c = cover[e.label, default: [:]][e.source, default: (false, 0)]
                c.staged = c.staged || e.staged; c.tst += e.tst
                cover[e.label, default: [:]][e.source] = c
            }
            for (label, bySource) in cover {
                for (src, c) in bySource.sorted(by: { $0.key < $1.key }) {
                    if let b = best[label] {
                        if (c.staged && !b.staged) || (c.staged == b.staged && c.tst > b.tst) { best[label] = (src, c.staged, c.tst) }
                    } else {
                        best[label] = (src, c.staged, c.tst)
                    }
                }
            }
            eps = eps.filter { best[$0.label]?.src == $0.source }
        }
        var byLabel: [Int: [Episode]] = [:]
        for e in eps { byLabel[e.label, default: []].append(e) }
        var main = [Episode?](repeating: nil, count: raw.days)
        var tst24 = [Double?](repeating: nil, count: raw.days)
        var nExtra = [Int?](repeating: nil, count: raw.days)
        var extra: [Episode] = []
        var allMain: [Int: Episode] = [:]
        for (label, list) in byLabel {
            let ordered = list.sorted { $0.tst > $1.tst }
            let first = ordered[0]
            if first.tst >= mainMinutes {
                extra += ordered.dropFirst()
                allMain[label] = first
                if label >= 0 && label < raw.days {
                    main[label] = first
                    tst24[label] = list.reduce(0) { $0 + $1.tst }
                    nExtra[label] = list.count - 1
                }
            } else {
                extra += ordered
            }
        }
        extra.sort { $0.onset < $1.onset }
        return Result(main: main, tst24: tst24, nExtra: nExtra, extra: extra, allMain: allMain, boundary: hour)
    }
}

extension Nights {
    /// A stretch of one sleep stage inside a night.
    public struct Span: Sendable, Codable, Equatable {
        public let start, end: Int
        public let stage: RawData.Stage
    }

    /// The stages of a main sleep from the source the night was read from, clipped to onset and wake,
    /// in-bed time left out and neighbouring stretches of the same stage joined.
    public static func stages(_ raw: RawData, of e: Episode) -> [Span] {
        let pieces = raw.sleep
            .filter { $0.source == e.source && $0.stage != .inBed && $0.end > e.onset && $0.start < e.wake }
            .sorted { $0.start < $1.start }
        var out: [Span] = []
        for p in pieces {
            let a = max(p.start, e.onset, out.last?.end ?? e.onset), b = min(p.end, e.wake)
            guard b > a else { continue }
            if let last = out.last, last.stage == p.stage, last.end == a {
                out[out.count - 1] = Span(start: last.start, end: b, stage: p.stage)
            } else {
                out.append(Span(start: a, end: b, stage: p.stage))
            }
        }
        return out
    }
}

extension Nights {
    /// Heart rate through a main sleep: 5-minute medians from onset to wake, with the night's mean and lowest.
    public struct Curve: Sendable, Codable, Equatable {
        public struct Point: Sendable, Codable, Equatable {
            /// Minutes after onset.
            public let minute: Double
            public let bpm: Double
        }

        public let onset: Int
        public let wake: Int
        public let points: [Point]
        public let mean: Double
        public let lowest: Double
        /// Wall-clock time of the lowest 5-minute median.
        public let lowestAt: Int
    }

    public static func curve(_ raw: RawData, of e: Episode, minutes step: Int = 5) -> Curve? {
        let samples = raw.heartRate.filter { $0.time >= e.onset && $0.time <= e.wake }
        guard samples.count >= 10 else { return nil }
        var bins: [Int: [Double]] = [:]
        for s in samples { bins[(s.time - e.onset) / (step * 60), default: []].append(s.bpm) }
        let points = bins.keys.sorted().compactMap { k -> Curve.Point? in
            Stats.median(bins[k]!).map { Curve.Point(minute: Double(k * step) + Double(step) / 2, bpm: $0) }
        }
        guard let low = points.min(by: { $0.bpm < $1.bpm }) else { return nil }
        let mean = samples.reduce(0) { $0 + $1.bpm } / Double(samples.count)
        return Curve(onset: e.onset, wake: e.wake, points: points, mean: mean, lowest: low.bpm,
                     lowestAt: e.onset + Int(low.minute * 60))
    }
}

extension Nights {
    /// Heart rate at rest in the 4 hours before a night's onset (design B_Recovery, "Akşam nabzı"): medians of the
    /// still samples every 15 minutes, the same samples the evening context reads.
    public struct Evening: Sendable, Codable, Equatable {
        public struct Point: Sendable, Codable, Equatable {
            /// Wall-clock seconds of the middle of the 15 minutes.
            public let time: Int
            public let bpm: Double
        }

        public let onset: Int
        public let points: [Point]
    }

    public static func evening(_ raw: RawData, of e: Episode, minutes step: Int = 15) -> Evening? {
        let from = e.onset - Daytime.eveningSeconds
        let still = raw.heartRate.filter { $0.time >= from && $0.time < e.onset && $0.motion == 1 }
        guard still.count >= Daytime.eveningMin else { return nil }
        var bins: [Int: [Double]] = [:]
        for s in still { bins[(s.time - from) / (step * 60), default: []].append(s.bpm) }
        let points = bins.keys.sorted().compactMap { k -> Evening.Point? in
            Stats.median(bins[k]!).map { Evening.Point(time: from + k * step * 60 + step * 30, bpm: $0) }
        }
        return points.count >= 2 ? Evening(onset: e.onset, points: points) : nil
    }
}
