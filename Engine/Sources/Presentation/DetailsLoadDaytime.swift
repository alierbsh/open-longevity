import Foundation
import Engine

extension Details {
    // MARK: Load

    public struct WorkoutRow: Sendable, Codable, Equatable {
        public let title: String
        public let meta: String
        public let load: String?
        /// Minutes in each of the watch's five heart-rate zones, when it wrote them.
        public let zones: [Double]?
    }

    /// The watch's zone minutes ("-137:60.0|137-150:12.5|…"), lowest zone first.
    static func zoneMinutes(_ s: String?) -> [Double]? {
        guard let s else { return nil }
        let v = s.split(separator: "|").compactMap { part in part.split(separator: ":").last.flatMap { Double($0) } }
        return v.count == 5 && v.contains(where: { $0 > 0 }) ? v : nil
    }

    public struct LoadDetail: Sendable, Codable {
        public let date: String
        public let subtitle: String
        public let title: String
        public let label: String
        public let value: String?
        public let word: String
        public let advice: String?
        /// The 7-day load and its usual band on one scale (0…1).
        public let scaleValue: Double?
        public let scaleBand: [Double]?
        public let facts: [Fact]
        public let todayTitle: String
        public let todayValue: String?
        public let todayRange: String?
        public let todayScale: Double?
        public let todayBand: [Double]?
        public let todayNote: String
        public let weekTitle: String
        public let weekLegend: [String]
        /// Each of the last 7 days: workouts and the rest, as shares of the highest day.
        public let weekWorkouts: [Double]
        public let weekOutside: [Double]
        public let weekLabels: [String]
        public let workoutsTitle: String
        public let workoutsTag: String
        public let workouts: [WorkoutRow]
        public let noWorkouts: String
        public let weeksTitle: String
        public let weeksLegend: String
        /// The last 8 weeks' 7-day loads with each week's band, on one scale.
        public let weeks: Series
        public let weeksNote: String
        public let howTitle: String
        public let how: String
        /// The week's bars under the finger: "Sal · 183 · antrenman 120".
        public var weekTips: [String]? = nil
        /// Today's load as it built up (from the day's samples).
        public var buildUp: LoadBuildUp? = nil
    }

    /// The day's load as a running total (design B_Load): every 15 minutes, against today's range.
    public struct LoadBuildUp: Sendable, Codable, Equatable {
        /// Share of the day (00:00 → 24:00) and the chart's scale (0 bottom … 1 top).
        public let points: [[Double]]
        public let bandLow: Double?
        public let bandHigh: Double?
        /// The update's place in the day (today only).
        public let now: Double?
        public let labels: [String]
        public let tips: [String]
        public let title: String
        public let legend: [String]
    }

    static func activityName(_ a: String, _ lang: Language) -> String {
        let tr = lang == .tr
        switch a {
        case "TraditionalStrengthTraining": return tr ? "Ağırlık antrenmanı" : "Strength training"
        case "FunctionalStrengthTraining": return tr ? "Fonksiyonel kuvvet" : "Functional strength"
        case "Running": return tr ? "Koşu" : "Run"
        case "Walking": return tr ? "Yürüyüş" : "Walk"
        case "Cycling": return tr ? "Bisiklet" : "Cycling"
        case "Hiking": return tr ? "Doğa yürüyüşü" : "Hike"
        case "Swimming": return tr ? "Yüzme" : "Swim"
        case "HighIntensityIntervalTraining": return "HIIT"
        case "CoreTraining": return tr ? "Core antrenmanı" : "Core training"
        case "Basketball": return tr ? "Basketbol" : "Basketball"
        case "Soccer": return tr ? "Futbol" : "Football"
        case "Tennis": return tr ? "Tenis" : "Tennis"
        case "Yoga": return "Yoga"
        default: return tr ? "Antrenman" : "Workout"
        }
    }

    static func load(_ p: Pipeline, _ s: Snapshot, today t: Today, todayStart: Int, day d: Int,
                     workouts: [RawData.WorkoutRecord], past: Bool = false, _ lang: Language) -> LoadDetail {
        let tr = lang == .tr
        let l = s.load
        let word: String
        switch l.label {
        case -1: word = tr ? "Hafif hafta" : "Light week"
        case 1: word = tr ? "Ağır hafta" : "Heavy week"
        case 0: word = tr ? "Alışılmış hafta" : "Usual week"
        default: word = l.state == .calibrating ? Words.calibrating(lang) : Words.noData(lang)
        }
        let top = max((l.bandHigh ?? 0) * 1.4, (l.week ?? 0) * 1.15, 1)
        let days = Array((d - 6)...d)
        let loads = days.map { $0 >= 0 ? p.daytime.load[$0] : nil }
        let fromWorkouts = loads.reduce(0.0) { $0 + ($1?.workouts ?? 0) }
        let total = loads.reduce(0.0) { $0 + ($1?.workouts ?? 0) + ($1?.outside ?? 0) }
        let weekStart = todayStart - 6 * 86_400
        let recent = workouts.filter { $0.start >= weekStart && $0.start < todayStart + 86_400 }.sorted { $0.start > $1.start }
        var facts = [Fact(value: l.today.map { Format.number($0, lang) } ?? "–",
                          label: past ? (tr ? "o gün" : "that day") : (tr ? "bugün, sürüyor" : "today, still going")),
                     Fact(value: String(recent.count), label: tr ? "antrenman" : "workouts")]
        if total > 0 {
            facts.append(Fact(value: Format.percent(fromWorkouts / total * 100, lang), label: tr ? "antrenmandan" : "from workouts"))
        }
        // Today's load against what keeps the week in range.
        let todayTop = max((l.todayHigh ?? 0) * 1.3, (l.today ?? 0) * 1.1, 1)
        let dayTop = max(loads.map { ($0?.workouts ?? 0) + ($0?.outside ?? 0) }.max() ?? 1, 1)
        // Each workout's load: the parts keep the loads of the workouts that started that day, in order.
        let firstDay = todayStart - d * 86_400
        func dayOf(_ t: Int) -> Int { Int((Double(t - firstDay) / 86_400).rounded(.down)) }
        let rows: [WorkoutRow] = recent.map { w in
            let day = dayOf(w.start)
            var load: String?
            if day >= 0, day < p.daytime.parts.count, let part = p.daytime.parts[day] {
                let same = workouts.filter { dayOf($0.start) == day }.sorted { $0.start < $1.start }
                if let k = same.firstIndex(of: w), k < part.workoutLoads.count, let v = part.workoutLoads[k] {
                    load = Format.number(v, lang)
                }
            }
            let minutes = w.minutes ?? Double(w.end - w.start) / 60
            let meta = Format.weekdaysShort[lang]![Format.Day(w.start).weekday] + " " + Format.clock(w.start) + " · "
                + Format.number(minutes, lang) + (tr ? " dk" : " min")
            return WorkoutRow(title: activityName(w.activity, lang), meta: meta, load: load, zones: zoneMinutes(w.zones))
        }
        // The last 8 weeks: a 7-day load every 7 days, each with its band.
        let weekDays = stride(from: d - 49, through: d, by: 7).map { $0 }
        let weekValues = weekDays.map { $0 >= 0 ? p.daytime.load[$0].week : nil }
        let weekBand = l.bandLow.flatMap { lo in l.bandHigh.map { (lo, $0) } }
        let dayLabels = days.map { $0 == d && !past ? (tr ? "Bugün" : "Today") : Format.weekdaysShort[lang]![Format.Day(todayStart - (d - $0) * 86_400).weekday] }
        let weekTips: [String] = loads.indices.map { k in
            guard let l = loads[k] else { return dayLabels[k] + " · " + (tr ? "veri yok" : "no data") }
            var tip = dayLabels[k] + " · " + Format.number(l.workouts + l.outside, lang)
            if l.workouts > 0 { tip += " · " + (tr ? "antrenman " : "workouts ") + Format.number(l.workouts, lang) }
            return tip
        }
        return LoadDetail(
            date: Format.shortDate(todayStart, lang),
            subtitle: tr ? "Son 7 gün · nabız yükü" : "Last 7 days · heart-rate load",
            title: tr ? "Yük" : "Load", label: tr ? "7 günlük yük" : "7-day load",
            value: l.week.map { Format.number($0, lang) }, word: word, advice: t.load.advice,
            scaleValue: l.week.map { min($0 / top, 1) },
            scaleBand: weekBand.map { [$0.0 / top, $0.1 / top] },
            facts: facts,
            todayTitle: past ? (tr ? "O gün" : "That day") : (tr ? "Bugün · şu ana kadar" : "Today · so far"),
            todayValue: l.today.map { Format.number($0, lang) },
            todayRange: t.loadTile.detail == nil ? nil : t.load.todayRange,
            todayScale: l.today.map { min($0 / todayTop, 1) },
            todayBand: l.todayLow.flatMap { lo in l.todayHigh.map { [lo / todayTop, $0 / todayTop] } },
            todayNote: tr ? "Aralık toparlanmana bağlı değil; alışılmış haftandan gelir." : "The range doesn't depend on your recovery; it comes from your usual week.",
            weekTitle: tr ? "Son 7 gün" : "Last 7 days",
            weekLegend: tr ? ["antrenman", "gün içi"] : ["workouts", "rest of the day"],
            weekWorkouts: loads.map { ($0?.workouts ?? 0) / dayTop },
            weekOutside: loads.map { ($0?.outside ?? 0) / dayTop },
            weekLabels: dayLabels,
            workoutsTitle: tr ? "Antrenmanlar" : "Workouts",
            workoutsTag: tr ? "yük · nabız bölgelerinde dakika" : "load · minutes in heart-rate zones",
            workouts: rows,
            noWorkouts: tr ? "Son 7 günde antrenman yok." : "No workouts in the last 7 days.",
            weeksTitle: tr ? "Son 8 hafta" : "Last 8 weeks",
            weeksLegend: tr ? "alışılmış aralık" : "usual range",
            weeks: Series.make(weekValues, band: weekBand, labels: Series.dates(weekDays, day: d, todayStart: todayStart, lang),
                               show: { Format.number($0, lang) }, latest: tr ? "Bu hafta" : "This week", lang),
            weeksNote: tr ? "Aralık, önceki 8 haftanın %15–%85’i. Ölçek senin haftaların; başkasıyla karşılaştırılmaz."
                          : "The range is the 15th–85th percentile of the previous 8 weeks. The scale is your own weeks; it isn't compared with anyone.",
            howTitle: tr ? "Nasıl hesaplanıyor?" : "How is this calculated?",
            how: tr ? "Nabzın dinlenmenin ne kadar üstünde, ne kadar süre kaldığından. Antrenman dışında yalnızca belirgin efor sayılır."
                    : "From how far above rest your heart rate was, and for how long. Outside workouts only clear effort counts.",
            weekTips: weekTips)
    }

    // MARK: Daytime

    public struct Episode: Sendable, Codable, Equatable {
        public let time: String
        public let mean: String
        public let note: String
    }

    public struct DaytimeDetail: Sendable, Codable {
        public let title: String
        public let subtitle: String
        public let sentence: String
        public let facts: [Fact]
        public let chart: Today.DayChart?
        public let chartNote: String
        public let episodesTitle: String
        public let episodes: [Episode]
        public let noEpisodes: String
        public let workoutNote: String?
        public let monthTitle: String
        public let monthValue: String?
        public let monthDetail: String?
        public let month: Series
        public let monthNote: String
        public let footer: String
    }

    static func daytime(_ p: Pipeline, _ s: Snapshot, today t: Today, todayStart: Int, day d: Int, updatedAt: Int?,
                        past: Bool = false, _ lang: Language) -> DaytimeDetail {
        let tr = lang == .tr
        let chart = t.day.chart
        var subtitle = past ? Format.shortDate(todayStart, lang) : (tr ? "Bugün" : "Today")
        if let w = p.nights.main[d]?.wake, let u = updatedAt {
            subtitle += " · " + Format.clock(w) + "–" + Format.clock(u)
        }
        let above = chart?.above ?? []
        let sentence: String
        if chart?.line.isEmpty ?? true {
            sentence = tr ? "Bugün henüz yeterli dururken ölçüm yok." : "Not enough readings at rest yet today."
        } else if above.isEmpty {
            sentence = tr ? "Dururken nabzın bugün alışılmış aralığında." : "Your heart rate at rest is in its usual range today."
        } else {
            sentence = tr ? "Dururken nabzın bugün çoğunlukla alışılmış aralığında; \(above.count) dönem üstündeydi."
                          : "Your heart rate at rest is mostly in its usual range today; \(above.count) stretch\(above.count == 1 ? " was" : "es were") above it."
        }
        var facts: [Fact] = []
        if let v = s.daytime.restingHR { facts.append(Fact(value: Format.number(v, lang), label: tr ? "dinlenme nabzı" : "resting heart rate")) }
        if d < p.daytime.sedCount.count, let n = p.daytime.sedCount[d] { facts.append(Fact(value: String(n), label: tr ? "dururken ölçüm" : "readings at rest")) }
        facts.append(Fact(value: String(above.count), label: tr ? "üstünde dönem" : "stretches above"))
        // Each stretch above usual with its mean and the usual value at that hour.
        let hours = s.daytime.hours
        let episodes: [Episode] = above.map { span in
            let hs = Array(Int(span.from)..<Int(span.to))
            let today = hs.compactMap { hours?.today[$0] }
            let mean = today.isEmpty ? nil : today.reduce(0, +) / Double(today.count)
            var note = tr ? "Alışılmışın üstünde." : "Above usual."
            if let h = hs.first, let u = hours?.usual[h], let sp = hours?.spread {
                note += tr ? " O saatin alışılmışı \(Format.number(u - Daytime.stripK * sp, lang))–\(Format.number(u + Daytime.stripK * sp, lang))."
                           : " The usual at that hour is \(Format.number(u - Daytime.stripK * sp, lang))–\(Format.number(u + Daytime.stripK * sp, lang))."
            }
            return Episode(time: Format.clock(Int(span.from * 3600)) + " – " + Format.clock(Int(span.to * 3600)),
                           mean: mean.map { (tr ? "ort. " : "avg ") + Format.number($0, lang) } ?? "", note: note)
        }
        let workoutNote: String? = chart.flatMap { c in
            guard !c.workouts.isEmpty else { return nil }
            let list = c.workouts.map { Format.clock(Int($0.from * 3600)) + "–" + Format.clock(Int($0.to * 3600)) }.joined(separator: ", ")
            return tr ? "\(list) antrenman ve sonraki birkaç saat değerlendirme dışı." : "\(list) workout and the hours after it are left out."
        }
        // The daytime resting value over 30 days.
        let days = Array((d - 29)...d)
        let values = days.map { $0 >= 0 ? p.daytime.dayRHR[$0] : nil }
        let range = d + 1 < p.monitor.count ? p.monitor[d + 1].range[.dayRHR] : s.monitor.ranges?[.dayRHR]
        let band = range.map { ($0.lowerBound, $0.upperBound) }
        var monthDetail: String?
        if let b = band {
            monthDetail = (tr ? "atım/dk · alışılmış " : "bpm · usual ") + Format.number(b.0, lang) + "–" + Format.number(b.1, lang)
        }
        let readings = d < p.daytime.sedCount.count ? p.daytime.sedCount[d] : nil
        return DaytimeDetail(
            title: tr ? "Gün içi" : "Daytime", subtitle: subtitle, sentence: sentence, facts: facts, chart: chart, chartNote: t.day.note,
            episodesTitle: tr ? "Dönemler" : "Stretches", episodes: episodes,
            noEpisodes: tr ? "Bugün alışılmışın üstünde bir dönem yok." : "No stretch above usual today.",
            workoutNote: workoutNote,
            monthTitle: tr ? "Gündüz dinlenme nabzı · 30 gün" : "Daytime resting heart rate · 30 days",
            monthValue: s.daytime.restingHR.map { Format.number($0, lang) },
            monthDetail: monthDetail,
            month: Series.make(values, band: band, labels: Series.dates(days, day: d, todayStart: todayStart, lang),
                               show: { Format.number($0, lang) + " " + Words.bpm(lang) }, latest: tr ? "Bugün" : "Today", lang),
            monthNote: tr ? "Hareketsiz, antrenman dışı örneklerin alt onda birliği" + (readings.map { "; bugün \($0) ölçüm." } ?? ".")
                          : "The lowest tenth of still readings outside workouts" + (readings.map { "; \($0) readings today." } ?? "."),
            footer: tr ? "Bu ekran stres ölçmez. Yalnızca dururken nabzının, o saatteki alışılmış değerine göre nerede olduğunu gösterir."
                       : "This screen doesn't measure stress. It only shows where your heart rate at rest sits against its usual value at that hour.")
    }
}
