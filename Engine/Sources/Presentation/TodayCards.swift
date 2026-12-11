import Foundation
import Engine

/// The design's Today cards (B_Today): the header line, Recovery's hero extras, the two small cards for Sleep
/// and Load, the daytime chart and the night vitals with their 14 nights.
extension Today {
    public struct Hero: Sendable, Codable {
        /// "bu sabah 07:02" / "this morning 07:02": the night it reads ended then.
        public let morning: String?
        /// The arc's ends: "altı" / "üstü".
        public let below: String
        public let above: String
    }

    /// Last night in the small Sleep card: "7:05", "tipik 7:20 · alışılmış", the stages, onset and wake.
    public struct SleepTile: Sendable, Codable {
        public struct Stage: Sendable, Codable, Equatable {
            public let stage: RawData.Stage
            /// Share of the night.
            public let share: Double
            /// Bar length: the deeper the stage, the longer (awake 0.34 … deep 1).
            public let depth: Double
        }

        public let caption: String
        public let value: String?
        public let detail: String?
        public let stages: [Stage]
        public let onset: String?
        public let wake: String?
    }

    /// The 7-day load in the small Load card with each day as a bar.
    public struct LoadTile: Sendable, Codable {
        public let caption: String
        public let value: String?
        public let detail: String?
        /// Each of the last 7 days' load against the highest of them (0…1, today last; nil: no load that day).
        public let bars: [Double?]
        public let first: String
        public let last: String
    }

    /// Today's still heart rate hour by hour, the usual band of each hour, workouts and the hours above usual.
    public struct DayChart: Sendable, Codable, Equatable {
        public struct Point: Sendable, Codable, Equatable {
            /// Hours since midnight.
            public let hour: Double
            public let value: Double
        }

        public struct BandPoint: Sendable, Codable, Equatable {
            public let hour: Double
            public let low: Double
            public let high: Double
        }

        public struct Span: Sendable, Codable, Equatable {
            public let from: Double
            public let to: Double
        }

        public let fromHour: Double
        public let toHour: Double
        /// Vertical scale, beats per minute, and the grid lines inside it.
        public let low: Double
        public let high: Double
        public let grid: [Double]
        /// Runs of the usual band (a gap where an hour has no usual value yet).
        public let band: [[BandPoint]]
        /// Runs of today's line.
        public let line: [[Point]]
        public let above: [Span]
        public let workouts: [Span]
        public let now: Double?
        public let fromLabel: String
        public let toLabel: String
        public let workoutLabel: String
    }

    public struct DayCard: Sendable, Codable {
        public let caption: String
        /// "dinlenme 61 atım/dk" / "resting 61 bpm", or why there is none yet.
        public let value: String
        public let chart: DayChart?
        public let note: String
    }

    public struct VitalTile: Sendable, Codable, Equatable {
        public let vital: Monitor.Vital
        public let label: String
        public let value: String?
        public let unit: String
        /// The nights on the tile's own scale (0 bottom … 1 top; nil: no value that night), today last.
        public let points: [Double?]
        /// The personal range on the same scale.
        public let bandLow: Double?
        public let bandHigh: Double?
    }

    public struct NightCard: Sendable, Codable {
        public let caption: String
        public let summary: String
        public let attention: Bool
        public let tiles: [VitalTile]
        public let note: String
    }

    // MARK: - Building them

    static func hero(_ s: Snapshot, past: Bool = false, _ lang: Language) -> Hero {
        let tr = lang == .tr
        var morning: String?
        if let w = s.sleep.wake {
            let clock = Format.clock(w)
            let early = ((w % 86_400) + 86_400) % 86_400 < 12 * 3600
            morning = early && !past ? (tr ? "bu sabah \(clock)" : "this morning \(clock)") : (tr ? "uyanış \(clock)" : "woke \(clock)")
        }
        return Hero(morning: morning, below: tr ? "altı" : "below", above: tr ? "üstü" : "above")
    }

    /// A night against the typical one counts as usual within this many minutes.
    public static let usualSleepMinutes = 30.0

    static func sleepTile(_ s: Snapshot.SleepCard, stages: [Nights.Span]?, _ lang: Language) -> SleepTile {
        let tr = lang == .tr
        var detail: String?
        if let t = s.typicalMinutes {
            detail = (tr ? "tipik " : "typical ") + Format.hoursMinutes(t)
            if let m = s.minutesAsleep {
                let word = abs(m - t) <= usualSleepMinutes ? (tr ? "alışılmış" : "usual") : (m < t ? (tr ? "kısa" : "short") : (tr ? "uzun" : "long"))
                detail! += " · " + word
            }
        }
        let spans = s.minutesAsleep == nil ? [] : (stages ?? [])
        let total = Double(spans.reduce(0) { $0 + $1.end - $1.start })
        let depth: [RawData.Stage: Double] = [.awake: 0.34, .rem: 0.58, .core: 0.78, .deep: 1, .unspecified: 0.78, .inBed: 0.2]
        return SleepTile(caption: tr ? "Uyku" : "Sleep",
                         value: s.minutesAsleep.map { Format.hoursMinutes($0) },
                         detail: detail,
                         stages: total > 0 ? spans.map { SleepTile.Stage(stage: $0.stage, share: Double($0.end - $0.start) / total,
                                                                         depth: depth[$0.stage] ?? 0.78) } : [],
                         onset: s.minutesAsleep == nil ? nil : s.onset.map { Format.clock($0) },
                         wake: s.minutesAsleep == nil ? nil : s.wake.map { Format.clock($0) })
    }

    static func loadTile(_ l: Snapshot.LoadCard, todayStart: Int, _ lang: Language) -> LoadTile {
        let tr = lang == .tr
        var detail: String?
        if let lo = l.bandLow, let hi = l.bandHigh {
            detail = (tr ? "alışılmış " : "usual ") + Format.number(lo, lang) + "–" + Format.number(hi, lang)
        }
        let recent = l.recent ?? []
        let top = max(recent.compactMap { $0 }.max() ?? 1, 1)
        let firstDay = Format.Day(todayStart - 6 * 86_400).weekday
        return LoadTile(caption: tr ? "Yük · 7 gün" : "Load · 7 days", value: l.week.map { Format.number($0, lang) }, detail: detail,
                        bars: recent.map { $0.map { max($0 / top, 0.04) } },
                        first: Format.weekdaysShort[lang]![firstDay], last: tr ? "bugün" : "today")
    }

    static func dayCard(_ d: Snapshot.DaytimeCard, workouts: [RawData.WorkoutRecord], todayStart: Int, now: Int?,
                        _ lang: Language) -> DayCard {
        let tr = lang == .tr
        let caption = tr ? "Gün içi · dururken nabız" : "Daytime · heart rate at rest"
        let value: String
        if let v = d.restingHR {
            value = tr ? "dinlenme \(Format.number(v, lang)) atım/dk" : "resting \(Format.number(v, lang)) bpm"
        } else if d.still == .none {
            value = Words.noData(lang)
        } else {
            value = tr ? "henüz oluşmadı" : "not ready yet"
        }
        guard let h = d.hours, d.still != .none else {
            return DayCard(caption: caption, value: value, chart: nil,
                           note: tr ? "Dururken nabız için saatten nabız ve hareket verisi gerekiyor." : "Heart rate at rest needs heart rate and motion from the watch.")
        }
        let k = Daytime.stripK
        let from = 7, to = 23
        // The usual band and today's line at the middle of each hour.
        var band: [[DayChart.BandPoint]] = [], line: [[DayChart.Point]] = [], above: [DayChart.Span] = []
        var bandRun: [DayChart.BandPoint] = [], lineRun: [DayChart.Point] = []
        var values: [Double] = []
        for hour in from..<to {
            let x = Double(hour) + 0.5
            if let u = h.usual[hour], let sp = h.spread {
                bandRun.append(.init(hour: x, low: u - k * sp, high: u + k * sp))
                values += [u - k * sp, u + k * sp]
            } else if !bandRun.isEmpty {
                band.append(bandRun)
                bandRun = []
            }
            if let v = h.today[hour] {
                lineRun.append(.init(hour: x, value: v))
                values.append(v)
                if let u = h.usual[hour], let sp = h.spread, v >= u + k * sp {
                    if let last = above.last, last.to == Double(hour) {
                        above[above.count - 1] = DayChart.Span(from: last.from, to: Double(hour + 1))
                    } else {
                        above.append(DayChart.Span(from: Double(hour), to: Double(hour + 1)))
                    }
                }
            } else if !lineRun.isEmpty {
                line.append(lineRun)
                lineRun = []
            }
        }
        if !bandRun.isEmpty { band.append(bandRun) }
        if !lineRun.isEmpty { line.append(lineRun) }
        let spans = workouts.compactMap { w -> DayChart.Span? in
            let a = Double(w.start - todayStart) / 3600, b = Double(w.end - todayStart) / 3600
            guard b > Double(from), a < Double(to) else { return nil }
            return DayChart.Span(from: max(a, Double(from)), to: min(b, Double(to)))
        }
        let lo = ((values.min() ?? 55) - 3) / 10, hi = ((values.max() ?? 75) + 3) / 10
        var low = lo.rounded(.down) * 10, high = hi.rounded(.up) * 10
        if high - low < 20 { high = low + 20 }
        if values.isEmpty { low = 50; high = 90 }
        let grid = stride(from: low + 10, to: high, by: 10).map { $0 }
        var nowHour: Double?
        if let now, now >= todayStart, now < todayStart + 86_400 { nowHour = min(Double(now - todayStart) / 3600, Double(to)) }
        let chart = DayChart(fromHour: Double(from), toHour: Double(to), low: low, high: high, grid: grid, band: band, line: line,
                             above: above, workouts: spans, now: nowHour, fromLabel: "07", toLabel: "23",
                             workoutLabel: tr ? "antrenman" : "workout")
        var note: String
        if band.isEmpty {
            note = tr ? "Her saatin alışılmış aralığı \(Daytime.profileMinDays) günlük veriden sonra çizilir."
                      : "Each hour's usual range is drawn after \(Daytime.profileMinDays) days of data."
        } else {
            note = tr ? "Yeşil bant saatin alışılmış aralığı." : "The green band is each hour's usual range."
        }
        if !above.isEmpty {
            let times = above.map { Format.clock(Int($0.from * 3600)) + "–" + Format.clock(Int($0.to * 3600)) }.joined(separator: ", ")
            note += tr ? " Turuncu: \(times) alışılmışın üstünde." : " Orange: \(times) above usual."
        }
        return DayCard(caption: caption, value: value, chart: chart, note: note)
    }

    static let vitalOrder: [Monitor.Vital] = [.sleepHR, .hrv, .resp, .wtemp, .spo2, .dayRHR]

    /// With the flag (design B_States): what such a cluster can mean, and what it isn't.
    static func flagNote(_ lang: Language) -> String {
        lang == .tr ? "Böyle toplu sapmalar bazen hastalık başlangıcıyla birlikte görülür. Teşhis değildir; bildirim gönderilmez, yalnız ekranda görünür."
                    : "Clusters like this sometimes come with the start of an illness. It isn't a diagnosis; no notification is sent, it only shows here."
    }

    static func nightCard(_ m: Snapshot.MonitorCard, _ lang: Language) -> NightCard {
        let tr = lang == .tr
        let line = vitals(m, lang)
        // The count in the header; drifting vitals go to the note.
        let parts = line.text.components(separatedBy: " · ")
        let summary = m.flag == true ? line.text : (parts.first ?? line.text)
        var note = tr ? "Son \(Pipeline.vitalNights) gece; bant kişisel aralığın." : "Last \(Pipeline.vitalNights) nights; the band is your personal range."
        if m.flag != true, parts.count > 1 {
            let drifting = parts.dropFirst().joined(separator: ", ")
            note += " " + drifting.prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + drifting.dropFirst() + "."
        }
        if m.flag == true { note = flagNote(lang) }
        let tiles = vitalOrder.map { tile($0, m, lang) }
        return NightCard(caption: tr ? "Gece vitalleri" : "Night vitals", summary: summary, attention: line.attention, tiles: tiles, note: note)
    }

    static func tile(_ v: Monitor.Vital, _ m: Snapshot.MonitorCard, _ lang: Language) -> VitalTile {
        let tr = lang == .tr
        let range = m.ranges?[v]
        let center = range.map { ($0.lowerBound + $0.upperBound) / 2 }
        // Values as the person reads them: HRV in ms, SpO₂ in percent, wrist temperature from its center.
        func shown(_ x: Double) -> Double {
            switch v {
            case .hrv: return Foundation.exp(x)
            case .spo2: return x * 100
            case .wtemp: return center.map { x - $0 } ?? x
            default: return x
            }
        }
        let series = (m.recent?[v] ?? []).map { $0.map(shown) }
        let band = range.map { (shown($0.lowerBound), shown($0.upperBound)) }
        let all = series.compactMap { $0 } + (band.map { [$0.0, $0.1] } ?? [])
        var points: [Double?] = series.map { _ in nil }, bandLow: Double?, bandHigh: Double?
        if let lo = all.min(), let hi = all.max() {
            let pad = max((hi - lo) * 0.12, 0.05)
            let a = lo - pad, b = hi + pad
            func y(_ x: Double) -> Double { (x - a) / (b - a) }
            points = series.map { $0.map(y) }
            bandLow = band.map { y($0.0) }
            bandHigh = band.map { y($0.1) }
        }
        let label: String, unit: String
        switch v {
        case .sleepHR: (label, unit) = (tr ? "Uyku nabzı" : "Sleep HR", tr ? "atım/dk" : "bpm")
        case .hrv: (label, unit) = ("HRV", "ms")
        case .resp: (label, unit) = (tr ? "Solunum" : "Respiration", tr ? "/dk" : "/min")
        case .wtemp: (label, unit) = (tr ? "Sıcaklık" : "Temp.", "°C")
        case .spo2: (label, unit) = ("SpO₂", "")
        case .dayRHR: (label, unit) = (tr ? "Gündüz" : "Daytime", tr ? "atım/dk" : "bpm")
        }
        var value: String?
        if let last = series.last, let x = last {
            switch v {
            case .resp: value = Format.number(x, decimals: 1, lang)
            case .wtemp: value = Format.number(x, decimals: 1, signed: center != nil, lang)
            case .spo2: value = Format.percent(x, lang)
            default: value = Format.number(x, lang)
            }
        }
        return VitalTile(vital: v, label: label, value: value, unit: unit, points: points, bandLow: bandLow, bandHigh: bandHigh)
    }
}
