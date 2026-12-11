import Foundation
import Engine

/// The pages behind Today's cards (design B_Recovery, B_Sleep, B_Vitals, B_Load, B_Daytime): what each card
/// summarises, night by night and hour by hour.
public struct Details: Sendable, Codable {
    /// A short series on its own scale (0 bottom … 1 top), with a band and its first and last labels.
    public struct Series: Sendable, Codable, Equatable {
        public let points: [Double?]
        public let bandLow: Double?
        public let bandHigh: Double?
        /// Points outside the band.
        public let outside: [Bool]
        /// What each point reads as under the finger ("3 Ara · 52 atım/dk"); nil where the point has no value.
        public var tips: [String?]? = nil
        /// The whole series in a sentence, for VoiceOver.
        public var summary: String? = nil

        /// A series with its tips and its sentence: `labels` names each point, `show` writes a value with its unit,
        /// `latest` names the last point ("Dün gece").
        static func make(_ values: [Double?], band: (Double, Double)?, pad: Double = 0.12, labels: [String],
                         show: (Double) -> String, latest: String, _ lang: Language) -> Series {
            var s = make(values, band: band, pad: pad)
            s.tips = values.indices.map { i in values[i].map { (i < labels.count ? labels[i] + " · " : "") + show($0) } }
            s.summary = spoken(values, band: band, show: show, latest: latest, lang)
            return s
        }

        /// "En düşük 48, en yüksek 56 atım/dk. Dün gece 52 atım/dk. Alışılmış aralık 49 atım/dk ile 55 atım/dk arası."
        static func spoken(_ values: [Double?], band: (Double, Double)?, show: (Double) -> String, latest: String,
                           _ lang: Language) -> String {
            let tr = lang == .tr
            let all = values.compactMap { $0 }
            guard let lo = all.min(), let hi = all.max() else { return tr ? "Veri yok." : "No data." }
            var parts = [tr ? "En düşük \(show(lo)), en yüksek \(show(hi))." : "Lowest \(show(lo)), highest \(show(hi))."]
            if let last = values.last ?? nil { parts.append("\(latest) \(show(last)).") }
            if let b = band {
                parts.append(tr ? "Alışılmış aralık \(show(b.0)) ile \(show(b.1)) arası." : "Usual range \(show(b.0)) to \(show(b.1)).")
            }
            return parts.joined(separator: " ")
        }

        /// Labels of the days `from`…`to` (day numbers of the pipeline) as "3 Ara".
        static func dates(_ days: [Int], day d: Int, todayStart: Int, _ lang: Language) -> [String] {
            days.map { Format.dayMonth(todayStart - (d - $0) * 86_400, lang) }
        }

        static func make(_ values: [Double?], band: (Double, Double)?, pad: Double = 0.12) -> Series {
            let all = values.compactMap { $0 } + (band.map { [$0.0, $0.1] } ?? [])
            guard let lo = all.min(), let hi = all.max() else {
                return Series(points: values.map { _ in nil }, bandLow: nil, bandHigh: nil, outside: values.map { _ in false })
            }
            let p = max((hi - lo) * pad, 0.05)
            let a = lo - p, b = hi + p
            func y(_ x: Double) -> Double { (x - a) / (b - a) }
            return Series(points: values.map { $0.map(y) }, bandLow: band.map { y($0.0) }, bandHigh: band.map { y($0.1) },
                          outside: values.map { v in
                              guard let v, let band else { return false }
                              return v < band.0 || v > band.1
                          })
        }
    }

    public struct Fact: Sendable, Codable, Equatable {
        public let value: String
        public let label: String
    }

    // MARK: Recovery

    public struct InputRow: Sendable, Codable, Equatable {
        public let name: String
        public let value: String?
        public let unit: String
        public let range: String?
        public let tag: String?
        public let zone: Words.Zone?
        public let series: Series
        /// Under the usual range, inside it, over it (−1, 0, 1), as Today's row marks it; nil without a place. The
        /// value is the pooled one Recovery reads, so this is not always where the chart's last night sits.
        public var side: Int? = nil
    }

    public struct NightCurve: Sendable, Codable, Equatable {
        /// Minutes after onset as a share of the night, and heart rate on the chart's scale (0 bottom … 1 top).
        public let points: [[Double]]
        /// Deep-sleep stretches as shares of the night.
        public let deep: [[Double]]
        public let summary: String
        public let onset: String
        public let wake: String
        /// Each point under the finger: "02:15 · 48 atım/dk".
        public var tips: [String]? = nil
    }

    /// Heart rate at rest in the 4 hours before sleep (design B_Recovery): 15-minute medians against the usual
    /// evening, from the night's samples.
    public struct EveningChart: Sendable, Codable, Equatable {
        /// Share of the 4 hours and the chart's scale (0 bottom … 1 top).
        public let points: [[Double]]
        public let bandLow: Double?
        public let bandHigh: Double?
        /// The start, the middle and the onset of the 4 hours, and the word at the onset ("uyku").
        public let labels: [String]
        public let sleep: String
        public let tips: [String]
        public let sentence: String
        /// The evening as a whole (the median of the 4 hours) on the same scale: the value the band and the sentence
        /// are about. The 15-minute values move more than that, so they are drawn faintly behind it.
        public var level: Double? = nil
        /// "this evening", "every 15 min", "usual evening".
        public var legend: [String]? = nil
    }

    public struct RecoveryDetail: Sendable, Codable {
        public let date: String
        public let subtitle: String
        public let title: String
        public let word: String
        public let evidence: String
        public let position: Double?
        public let legend: [String]
        public let facts: [Fact]
        public let inputsTitle: String
        public let inputsLegend: String
        public let inputs: [InputRow]
        public let inputsNote: String
        public let nightTitle: String
        public let nightLegend: [String]
        public let night: NightCurve?
        public let contextTitle: String
        public let sleepName: String
        public let sleepSentence: String
        /// The last 7 nights against the typical one: shares of the longest, and whether each was short.
        public let sleepBars: [Double?]
        public let sleepTypical: Double?
        public let dayLabels: [String]
        public let eveningName: String
        public let evening: String?
        public let contextNote: String
        public let monthTitle: String
        public let monthLegend: [String]
        public let month: Series
        public let monthMean: [Double?]
        public let monthNote: String
        public let howTitle: String
        public let how: String
        /// The week's sleep bars under the finger: "Pzt · 7 sa 20 dk".
        public var sleepTips: [String?]? = nil
        /// The month in a sentence, for VoiceOver.
        public var monthSummary: String? = nil
        /// Calibrating: nights done of the 14 the range needs (the progress dots).
        public var progress: Int? = nil
        public var eveningChart: EveningChart? = nil
    }

    // MARK: Sleep

    public struct StageRow: Sendable, Codable, Equatable {
        public let name: String
        public let duration: String
        public let share: String
        public let stage: RawData.Stage
    }

    public struct Block: Sendable, Codable, Equatable {
        public let stage: RawData.Stage
        public let from: Double
        public let to: Double
    }

    public struct Tick: Sendable, Codable, Equatable {
        public let at: Double
        public let label: String
    }

    public struct Window: Sendable, Codable, Equatable {
        /// Onset and wake as hours on a clock that starts at 18:00 (0…24).
        public let from: Double
        public let to: Double
    }

    public struct SleepDetail: Sendable, Codable {
        public let date: String
        public let subtitle: String
        public let title: String
        public let durationLabel: String
        public let duration: String?
        public let unit: String
        public let word: String
        public let sentence: String
        /// Last night on a 5–9 hour scale, with the typical night's band.
        public let scale: [Double]
        public let scaleValue: Double?
        public let scaleBand: [Double]?
        public let scaleLabels: [String]
        public let facts: [Fact]
        public let stagesTitle: String
        public let stagesTag: String
        public let stages: [Today.SleepTile.Stage]
        public let stageRows: [StageRow]
        public let stagesNote: String
        public let windowsTitle: String
        public let windowsLegend: [String]
        public let windows: [Window?]
        public let bedtime: Window?
        public let windowsLabels: [String]
        public let windowsNote: String
        public let vitalsTitle: String
        public let vitals: String
        public let howTitle: String
        public let how: String
        /// The 14 nights under the finger: "3 Ara · 23:48–07:02".
        public var windowTips: [String?]? = nil
        /// The 14 nights' dates under the chart: "24 Kas".
        public var windowDates: [String]? = nil
        /// Each stage stretch: "Derin · 01:10–01:45" (same order as `blocks`).
        public var stageTips: [String]? = nil
        /// The hypnogram: each stretch from onset (0) to wake (1), and hour marks between them.
        public var blocks: [Block]? = nil
        public var ticks: [Tick]? = nil
        /// The stages in sentences, for VoiceOver: through the night, and as shares of sleep.
        public var stagesSummary: String? = nil
        public var sharesSummary: String? = nil
        /// Inside the dial: the 14-day regularity index and its label.
        public var dialCenter: String? = nil
        public var dialCenterLabel: String? = nil
        public var dialSummary: String? = nil
        /// The hypnogram's four lanes from the top: awake, REM, core, deep.
        public var lanes: [String]? = nil
        public var onset: String? = nil
        public var wake: String? = nil
        /// The 24-hour regularity dial: the 14 nights as rings, oldest inside.
        public var dialTitle: String? = nil
        public var dialLegend: String? = nil
        /// The middle half of the 14 onsets and wakes: "23:30–00:25", with their labels.
        public var dialFacts: [Fact]? = nil
        public var dialNote: String? = nil
    }

    // MARK: Vitals

    public struct VitalRow: Sendable, Codable, Equatable {
        public let label: String
        public let value: String?
        public let unit: String
        public let series: Series
        public let note: String
    }

    public struct VitalsDetail: Sendable, Codable {
        public let date: String
        public let title: String
        public let subtitle: String
        public let sentence: String
        public let flag: String
        public let flagged: Bool
        public let flagNote: String?
        public let drift: [String]
        public let rows: [VitalRow]
        public let note: String
    }

    public let recovery: RecoveryDetail
    public let sleep: SleepDetail
    public let vitals: VitalsDetail
    public let load: LoadDetail
    public let daytime: DaytimeDetail

    /// `daysAgo`: an earlier day opened from the day pill ("O sabah" instead of "Bu sabah"). `samples`: the samples
    /// read around this day, for the evening before the night and the day's load as it built up.
    public init(_ p: Pipeline, snapshot s: Snapshot, today: Today, trends: TrendsPage, firstDay: Int, day d: Int,
                workouts: [RawData.WorkoutRecord], stages: [Nights.Span]?, night: Nights.Curve?, updatedAt: Int?,
                daysAgo: Int = 0, samples: RawData? = nil, _ lang: Language) {
        let todayStart = firstDay + d * 86_400
        let past = daysAgo > 0
        var recovery = Self.recovery(p, s, today: today, trends: trends, todayStart: todayStart, day: d, stages: stages, night: night,
                                     past: past, lang)
        if let samples { recovery.eveningChart = Self.evening(p, s, raw: samples, day: d, lang) }
        self.recovery = recovery
        sleep = Self.sleep(p, s, today: today, todayStart: todayStart, day: d, stages: stages, lang)
        vitals = Self.vitals(p, s, todayStart: todayStart, day: d, lang)
        var load = Self.load(p, s, today: today, todayStart: todayStart, day: d, workouts: workouts, past: past, lang)
        if let samples {
            load.buildUp = Self.buildUp(p, s, raw: samples, todayStart: todayStart, day: d, until: past ? nil : updatedAt, lang)
        }
        self.load = load
        daytime = Self.daytime(p, s, today: today, todayStart: todayStart, day: d, updatedAt: updatedAt, past: past, lang)
    }

    // MARK: - Recovery

    static func recovery(_ p: Pipeline, _ s: Snapshot, today t: Today, trends: TrendsPage, todayStart: Int, day d: Int,
                         stages: [Nights.Span]?, night: Nights.Curve?, past: Bool = false, _ lang: Language) -> RecoveryDetail {
        let tr = lang == .tr
        let r = s.recovery
        let inUsual = r.readings.values.filter { ($0.z.map { abs($0) <= 1 }) ?? false }.count
        let evidence: String
        switch r.state {
        case .partial, .full:
            evidence = tr ? "\(r.inputs) girdinin \(Format.trPossessive(inUsual)) alışılmış aralığında" : "\(inUsual) of \(r.inputs) inputs in their usual range"
        default:
            evidence = t.recovery.evidence
        }
        var facts = [Fact(value: tr ? "\(min(r.rangeNights, Recovery.baselineWindow)) gece" : "\(min(r.rangeNights, Recovery.baselineWindow)) nights",
                          label: tr ? "kişisel aralık" : "personal range"),
                     Fact(value: "\(r.inputs)/4", label: tr ? "girdi ölçüldü" : "inputs measured")]
        if let w = s.sleep.wake { facts.append(Fact(value: Format.clock(w), label: tr ? "sabitlendi" : "settled")) }

        // Each input over the last 14 nights against tonight's usual range.
        let nights = Array((d - 13)...d)
        let nightLabels = Series.dates(nights, day: d, todayStart: todayStart, lang)
        let lastNight = tr ? "Dün gece" : "Last night"
        let rows: [InputRow] = Today.chipOrder.map { i in
            let chip = t.recovery.chips.first { $0.input == i }
            let values: [Double?] = nights.map { n in
                guard n >= 0, n < p.nightTable.count, let t = p.nightTable[n] else { return nil }
                switch i {
                case .sleepHR: return t.hrTrim
                case .hrv: return t.lnNorm.map(Foundation.exp)
                case .resp: return t.resp
                case .wtemp: return t.wtemp
                }
            }
            let usual = p.recovery[d].usual[i]
            var band = usual.map { i == .hrv ? (Foundation.exp($0.lowerBound), Foundation.exp($0.upperBound)) : ($0.lowerBound, $0.upperBound) }
            var shown = values
            if i == .wtemp, let b = band {
                // Wrist temperature from the middle of its range, as on Today.
                let c = (b.0 + b.1) / 2
                shown = values.map { $0.map { $0 - c } }
                band = (b.0 - c, b.1 - c)
            }
            let unit = chip?.unit ?? ""
            let show = { (x: Double) -> String in
                let text: String
                switch i {
                case .resp: text = Format.number(x, decimals: 1, lang)
                case .wtemp: text = Format.number(x, decimals: 1, signed: usual != nil, lang)
                default: text = Format.number(x, lang)
                }
                return unit.isEmpty ? text : text + " " + unit
            }
            // The row's word as Today writes it, with "well" once it is beyond two spreads.
            let side = chip.flatMap { Trail.measure($0, lang).side }
            var tag = chip?.zone.map { Words.zone($0, lang) }
            if let side, side != 0 {
                let far = chip?.zone == .far
                tag = tr ? "alışılmışın " + (far ? "çok " : "") + (side > 0 ? "üstünde" : "altında")
                         : (far ? "well " : "") + (side > 0 ? "above" : "below") + " usual"
            }
            var row = InputRow(name: Words.input(i, lang), value: chip?.value, unit: unit, range: chip?.usual,
                               tag: tag, zone: chip?.zone,
                               series: Series.make(shown, band: band, labels: nightLabels, show: show, latest: lastNight, lang))
            row.side = side
            return row
        }

        // Through the night: 5-minute heart rate with deep sleep shaded.
        var curve: NightCurve?
        if let night, night.wake > night.onset {
            let length = Double(night.wake - night.onset) / 60
            let values = night.points.map(\.bpm)
            let lo = (values.min() ?? 40) - 2, hi = (values.max() ?? 80) + 2
            let deep = (stages ?? []).filter { $0.stage == .deep }.map {
                [Double($0.start - night.onset) / 60 / length, Double($0.end - night.onset) / 60 / length]
            }
            let summary = tr ? "atım/dk ortalama · en düşük \(Format.number(night.lowest, lang))"
                             : "bpm average · lowest \(Format.number(night.lowest, lang))"
            curve = NightCurve(points: night.points.map { [$0.minute / length, ($0.bpm - lo) / (hi - lo)] }, deep: deep,
                               summary: Format.number(night.mean, lang) + " " + summary,
                               onset: Format.clock(night.onset), wake: Format.clock(night.wake),
                               tips: night.points.map {
                                   Format.clock(night.onset + Int($0.minute * 60)) + " · " + Format.number($0.bpm, lang) + " " + Words.bpm(lang)
                               })
        }

        // Context: the last 7 nights' sleep against the typical night; the evening heart rate.
        let week = Array((d - 6)...d)
        let minutes: [Double?] = week.map { $0 >= 0 ? p.nights.main[$0]?.tst : nil }
        let top = max(minutes.compactMap { $0 }.max() ?? 1, p.sleep[d].typical ?? 1, 1)
        let dayNames = week.map { Format.weekdaysShort[lang]![Format.Day(todayStart - (d - $0) * 86_400).weekday] }
        let evening: String? = s.recovery.eveningContext == true
            ? (tr ? "Uykudan önceki 4 saatte nabzın, dururken alışılmışın üstündeydi." : "In the 4 hours before sleep your heart rate at rest was above usual.")
            : nil

        // The last 30 days of Recovery from Trends.
        let month = Array((trends.metrics.first { $0.kind == .recovery }?.days ?? []).suffix(30))
        var monthSeries = Series.make(month.map(\.value), band: (-1, 1), pad: 0.05)
        let monthMean = Series.make(month.map(\.mean), band: (-1, 1), pad: 0.05)
        let monthLabels = Series.dates(Array((d - month.count + 1)...d), day: d, todayStart: todayStart, lang)
        monthSeries.tips = month.indices.map { k in
            month[k].value.map { monthLabels[k] + " · " + Words.level(Recovery.level($0), lang) }
        }
        let measured = month.compactMap(\.value)
        let usualMornings = measured.filter { abs($0) <= 1 }.count
        let monthSummary = measured.isEmpty ? (tr ? "Veri yok." : "No data.")
            : (tr ? "Ölçülen \(measured.count) sabahın \(Format.trPossessive(usualMornings)) alışılmış aralıkta."
                  : "\(usualMornings) of \(measured.count) measured mornings in the usual range.")
        let sleepTips: [String?] = week.indices.map { k in
            minutes[k].map { dayNames[k] + " · " + Format.duration(minutes: $0, lang) }
        }

        return RecoveryDetail(
            date: Format.shortDate(todayStart, lang),
            subtitle: past ? (tr ? "O sabah · önceki gecenin ana uykusundan" : "That morning · from the night before's main sleep")
                           : (tr ? "Bu sabah · dün gecenin ana uykusundan" : "This morning · from last night's main sleep"),
            title: tr ? "Toparlanma" : "Recovery",
            word: t.recovery.word, evidence: evidence, position: t.recovery.position,
            legend: tr ? ["alışılmış", "yakın", "uzak"] : ["usual", "near", "far"],
            facts: facts,
            inputsTitle: tr ? "Girdiler · son 14 gece" : "Inputs · last 14 nights",
            inputsLegend: tr ? "alışılmış aralık" : "usual range",
            inputs: rows,
            inputsNote: tr ? "Turuncu: alışılmışın dışı." : "Orange: outside usual.",
            nightTitle: tr ? "Gece boyunca" : "Through the night",
            nightLegend: tr ? ["nabız", "derin uyku"] : ["heart rate", "deep sleep"],
            night: curve,
            contextTitle: tr ? "Bağlam" : "Context",
            sleepName: tr ? "Uyku süresi" : "Sleep duration",
            sleepSentence: t.sleep.sentence,
            sleepBars: minutes.map { $0.map { $0 / top } },
            sleepTypical: p.sleep[d].typical.map { $0 / top },
            dayLabels: dayNames,
            eveningName: tr ? "Akşam nabzı" : "Evening heart rate",
            evening: evening,
            contextNote: tr ? "Bağlam skora girmez; yorumu kolaylaştırır." : "Context doesn't enter the score; it helps reading it.",
            monthTitle: tr ? "Son 30 gün" : "Last 30 days",
            monthLegend: tr ? ["7 günlük ort.", "alışılmış"] : ["7-day avg", "usual"],
            month: monthSeries,
            monthMean: monthMean.points,
            monthNote: tr ? "Noktalar her sabahın değeri, çizgi 7 günlük ortalama, bant alışılmış aralık."
                          : "Dots are each morning's value, the line the 7-day average, the band the usual range.",
            howTitle: tr ? "Nasıl hesaplanıyor?" : "How is this calculated?",
            how: tr ? "Dört gece değeri, senin son 28 gecene göre. Yaşa ya da nüfus ortalamasına göre değil."
                    : "Four overnight values, compared with your last 28 nights. Not with your age or a population average.",
            sleepTips: sleepTips, monthSummary: monthSummary, progress: t.recovery.progress)
    }

    /// The evening before last night: still heart rate against the usual evening (the 28 evenings before).
    static func evening(_ p: Pipeline, _ s: Snapshot, raw: RawData, day d: Int, _ lang: Language) -> EveningChart? {
        let tr = lang == .tr
        guard d >= 0, d < p.nights.main.count, let e = p.nights.main[d], let ev = Nights.evening(raw, of: e) else { return nil }
        let base = Baseline.rolling(p.daytime.parts.map { $0?.evening }, spec: .init(window: 28))
        var band: (Double, Double)?
        if d < base.count, base[d].state != .noBaseline, let c = base[d].center, let sp = base[d].spread {
            band = (c - sp, c + sp)
        }
        // The evening's median, as the ledger keeps it (the band is made of these).
        let level = d < p.daytime.parts.count ? p.daytime.parts[d]?.evening : nil
        let values = ev.points.map(\.bpm) + (band.map { [$0.0, $0.1] } ?? []) + (level.map { [$0] } ?? [])
        let lo = (values.min() ?? 50) - 2, hi = (values.max() ?? 80) + 2
        let from = e.onset - Daytime.eveningSeconds
        func y(_ v: Double) -> Double { (v - lo) / max(hi - lo, 1) }
        let above = s.recovery.eveningContext == true
        var sentence: String
        if above {
            sentence = tr ? "Uykudan önceki 4 saatte, dururken alışılmışın üstündeydi" : "In the 4 hours before sleep your heart rate at rest was above usual"
            // When it came back into the usual range and stayed there, read on the last hour's median so that a
            // single 15-minute value doesn't decide it.
            let hour = ev.points.indices.map { i -> Double in
                let v = ev.points[max(0, i - 3)...i].map(\.bpm).sorted()
                return v.count % 2 == 1 ? v[v.count / 2] : (v[v.count / 2 - 1] + v[v.count / 2]) / 2
            }
            if let b = band, let last = hour.lastIndex(where: { $0 > b.1 }), last < ev.points.count - 1 {
                let t = ev.points[last + 1].time - 450
                sentence += tr ? "; \(Format.clockFromTurkish(t)) sonra indi" : "; it came down after \(Format.clock(t))"
            }
            sentence += "."
        } else if band != nil {
            sentence = tr ? "Uykudan önceki 4 saatte, dururken alışılmış aralığındaydı." : "In the 4 hours before sleep your heart rate at rest was in its usual range."
        } else {
            sentence = tr ? "Uykudan önceki 4 saatte dururken nabız. Alışılmış akşamın 5 akşamdan sonra çizilir."
                          : "Heart rate at rest in the 4 hours before sleep. Your usual evening is drawn after 5 evenings."
        }
        return EveningChart(points: ev.points.map { [Double($0.time - from) / Double(Daytime.eveningSeconds), y($0.bpm)] },
                            bandLow: band.map { y($0.0) }, bandHigh: band.map { y($0.1) },
                            labels: [Format.clock(from), Format.clock(from + Daytime.eveningSeconds / 2), Format.clock(e.onset)],
                            sleep: tr ? "uyku" : "sleep",
                            tips: ev.points.map { Format.clock($0.time) + " · " + Format.number($0.bpm, lang) + " " + Words.bpm(lang) },
                            sentence: sentence,
                            level: level.map(y),
                            legend: tr ? ["bu akşam", "15 dakikada bir", "alışılmış akşam"] : ["this evening", "every 15 min", "usual evening"])
    }

    /// The day's load as it built up, every 15 minutes up to the update (an earlier day: the whole day).
    static func buildUp(_ p: Pipeline, _ s: Snapshot, raw: RawData, todayStart: Int, day d: Int, until: Int?,
                        _ lang: Language) -> LoadBuildUp? {
        let tr = lang == .tr
        guard d >= 0, d < p.daytime.anchor.count, let rest = p.daytime.anchor[d] else { return nil }
        let steps = Load.buildUp(dayStart: todayStart, heartRate: raw.heartRate.map { Load.HeartRate(time: $0.time, bpm: $0.bpm) },
                                 workouts: raw.workouts.map {
                                     Load.Workout(start: $0.start, end: $0.end, minutes: $0.minutes ?? .nan, hrAvg: $0.hrAvg, hrMax: $0.hrMax)
                                 },
                                 anchor: rest, hrMax: p.daytime.hrMax, female: p.female)
        // Only when the samples cover the day: some heart rate from its first hours.
        guard raw.heartRate.contains(where: { $0.time >= todayStart && $0.time < todayStart + 6 * 3600 }) else { return nil }
        let end = min(until ?? todayStart + 86_400, todayStart + 86_400)
        guard end > todayStart else { return nil }
        var marks: [(time: Int, load: Double)] = []
        var k = 0, total = 0.0
        for t in stride(from: todayStart, through: end, by: 900) {
            while k < steps.count && steps[k].time <= t {
                total = steps[k].load
                k += 1
            }
            marks.append((t, total))
        }
        let l = s.load
        let top = max((l.todayHigh ?? 0) * 1.15, total * 1.1, 1)
        return LoadBuildUp(points: marks.map { [Double($0.time - todayStart) / 86_400, $0.load / top] },
                           bandLow: l.todayLow.map { $0 / top }, bandHigh: l.todayHigh.map { $0 / top },
                           now: until == nil ? nil : Double(end - todayStart) / 86_400,
                           labels: ["00", "06", "12", "18", "24"],
                           tips: marks.map { Format.clock($0.time) + " · " + Format.number($0.load, lang) },
                           title: tr ? "Gün içinde nasıl birikti" : "How it built up through the day",
                           legend: [tr ? "birikmiş yük" : "load so far", tr ? "bugünün aralığı" : "today's range"])
    }

    // MARK: - Sleep

    /// The clock the windows are drawn on starts at 18:00.
    static func evening(_ t: Int) -> Double {
        let h = Double(((t % 86_400) + 86_400) % 86_400) / 3600
        return (h - 18 + 24).truncatingRemainder(dividingBy: 24)
    }

    static func sleep(_ p: Pipeline, _ s: Snapshot, today t: Today, todayStart: Int, day d: Int, stages: [Nights.Span]?,
                      _ lang: Language) -> SleepDetail {
        let tr = lang == .tr
        let e = p.nights.main[d]
        let sc = s.sleep
        var subtitle = tr ? "Dün gece" : "Last night"
        if let e { subtitle += " · " + Format.clock(e.onset) + " – " + Format.clock(e.wake) }
        let word: String
        if let m = sc.minutesAsleep, let typ = sc.typicalMinutes {
            word = abs(m - typ) <= Today.usualSleepMinutes ? (tr ? "Alışılmış" : "Usual")
                : (m < typ ? (tr ? "Kısa" : "Short") : (tr ? "Uzun" : "Long"))
        } else {
            word = sc.minutesAsleep == nil ? Words.noData(lang) : Words.calibrating(lang)
        }
        // 5 to 9 hours.
        func onScale(_ minutes: Double) -> Double { min(max((minutes / 60 - 5) / 4, 0), 1) }
        var facts: [Fact] = []
        if let e {
            facts.append(Fact(value: Format.clock(e.onset), label: tr ? "uykuya dalış" : "asleep"))
            facts.append(Fact(value: Format.clock(e.wake), label: tr ? "uyanış" : "awake"))
            let share = e.span > 0 ? e.awake / e.span * 100 : 0
            facts.append(Fact(value: Format.number(e.awake, lang) + (tr ? " dk" : " min"),
                              label: (tr ? "uyanık · " : "awake · ") + Format.percent(share, lang)))
        }
        // Stages: time in each.
        let spans = stages ?? []
        let total = Double(spans.reduce(0) { $0 + $1.end - $1.start })
        let order: [(RawData.Stage, String, String)] = [(.deep, "Derin", "Deep"), (.core, "Çekirdek", "Core"), (.rem, "REM", "REM"),
                                                        (.awake, "Uyanık", "Awake")]
        let asleep = Double(spans.filter { $0.stage.asleep }.reduce(0) { $0 + $1.end - $1.start })
        let stageRows: [StageRow] = total > 0 ? order.compactMap { stage, trName, enName in
            let secs = Double(spans.filter { $0.stage == stage }.reduce(0) { $0 + $1.end - $1.start })
            guard secs > 0 || stage != .awake else {
                return StageRow(name: tr ? trName : enName, duration: "0:00", share: tr ? "bölünmemiş" : "unbroken", stage: stage)
            }
            let share = stage == .awake ? "" : Format.percent(asleep > 0 ? secs / asleep * 100 : 0, lang)
            return StageRow(name: tr ? trName : enName, duration: Format.hoursMinutes(secs / 60), share: share, stage: stage)
        } : []
        // The last 14 nights' windows and tonight's bedtime window.
        let nights = Array((d - 13)...d)
        let windows: [Window?] = nights.map { n in
            guard n >= 0, let e = p.nights.main[n] else { return nil }
            let from = evening(e.onset)
            return Window(from: from, to: from + Double(e.wake - e.onset) / 3600)
        }
        let nightLabels = Series.dates(nights, day: d, todayStart: todayStart, lang)
        let windowTips: [String?] = nights.indices.map { k in
            guard nights[k] >= 0, let e = p.nights.main[nights[k]] else { return nil }
            return nightLabels[k] + " · " + Format.clock(e.onset) + "–" + Format.clock(e.wake)
        }
        let stageNames: [RawData.Stage: (String, String)] = [.deep: ("Derin", "Deep"), .core: ("Çekirdek", "Core"), .rem: ("REM", "REM"),
                                                            .awake: ("Uyanık", "Awake"), .unspecified: ("Uyku", "Asleep")]
        let shown = sc.minutesAsleep == nil ? [] : spans
        let stageTips: [String] = shown.map { span in
            let name = stageNames[span.stage].map { tr ? $0.0 : $0.1 } ?? ""
            return name + " · " + Format.clock(span.start) + "–" + Format.clock(span.end)
        }
        // The hypnogram on the night from onset to wake, with a mark every two hours.
        var blocks: [Block] = [], ticks: [Tick] = []
        var stagesSummary: String?, sharesSummary: String?
        if let e, e.wake > e.onset, !shown.isEmpty {
            let length = Double(e.wake - e.onset)
            func at(_ t: Int) -> Double { min(max(Double(t - e.onset) / length, 0), 1) }
            blocks = shown.map { Block(stage: $0.stage, from: at($0.start), to: at($0.end)) }
            // Whole hours at least an hour from onset and wake, so their labels stay clear of the ends' labels.
            var t = ((e.onset + 3600 + 3599) / 3600) * 3600
            while t <= e.wake - 3600 {
                ticks.append(Tick(at: at(t), label: Format.clock(t)))
                t += 7200
            }
            // Where deep sleep and REM fell: the first and the second half of the night.
            let half = e.onset + Int(length / 2)
            func seconds(_ stage: RawData.Stage, before: Bool) -> Double {
                Double(shown.filter { $0.stage == stage }.reduce(0) { sum, sp in
                    let a = before ? sp.start : max(sp.start, half), b = before ? min(sp.end, half) : sp.end
                    return sum + max(b - a, 0)
                })
            }
            let deep = seconds(.deep, before: true) + seconds(.deep, before: false)
            let rem = seconds(.rem, before: true) + seconds(.rem, before: false)
            var parts: [String] = []
            if deep > 0 {
                let early = Format.percent(seconds(.deep, before: true) / deep * 100, lang)
                parts.append(tr ? "derin uykunun \(early) kadarı gecenin ilk yarısında" : "\(early) of deep sleep in the first half of the night")
            }
            if rem > 0 {
                let late = Format.percent(seconds(.rem, before: false) / rem * 100, lang)
                parts.append(tr ? "REM’in \(late) kadarı ikinci yarısında" : "\(late) of REM in the second half")
            }
            stagesSummary = (tr ? "Uyku evreleri gece boyunca" : "Sleep stages through the night")
                + (parts.isEmpty ? "." : ": " + parts.joined(separator: ", ") + ".")
            let asleepRows = stageRows.filter { $0.stage != .awake }
            sharesSummary = (tr ? "Uykunun " : "Sleep: ") + asleepRows.map { "\($0.name) \($0.duration), \($0.share)" }.joined(separator: "; ") + "."
        }
        // The dial: the middle half of the 14 onsets and wakes, on the clock that starts at 18:00.
        func clock(_ h: Double) -> String { Format.clock(Int(((h + 18).truncatingRemainder(dividingBy: 24)) * 3600)) }
        func middleHalf(_ hours: [Double]) -> String? {
            guard hours.count >= 5 else { return nil }
            let v = hours.sorted()
            let a = v[Int((Double(v.count - 1) * 0.25).rounded())], b = v[Int((Double(v.count - 1) * 0.75).rounded())]
            return clock(a) + "–" + clock(b)
        }
        var dialFacts: [Fact] = []
        let onsetHalf = middleHalf(windows.compactMap { $0?.from }), wakeHalf = middleHalf(windows.compactMap { $0?.to })
        if let a = onsetHalf { dialFacts.append(Fact(value: a, label: tr ? "dalış" : "asleep")) }
        if let b = wakeHalf { dialFacts.append(Fact(value: b, label: tr ? "uyanış" : "awake")) }
        let firstShown = nights.firstIndex { $0 >= 0 && p.nights.main[$0] != nil }
        let onsets = windows.compactMap { $0?.from }.sorted()
        var bedtime: Window?
        if onsets.count >= 5 {
            let mid = onsets[onsets.count / 2]
            bedtime = Window(from: mid - 0.5, to: mid + 0.5)
        }
        let windowsNote: String
        if let b = bedtime {
            dialFacts.append(Fact(value: clock(b.from) + "–" + clock(b.to), label: tr ? "bu gece yatış" : "bedtime tonight"))
            windowsNote = tr ? "Bu gece için yatış aralığın \(clock(b.from))–\(clock(b.to)): son 14 gecenin ortanca yatışı ±30 dk."
                             : "Tonight's bedtime window is \(clock(b.from))–\(clock(b.to)): the median of the last 14 onsets ±30 min."
        } else {
            windowsNote = tr ? "Yatış aralığı en az 5 geceyle çizilir." : "The bedtime window is drawn after 5 nights."
        }
        let mean7 = Array((d - 6)...d).compactMap { $0 >= 0 ? p.nights.main[$0]?.tst : nil }
        var sentence = t.sleep.sentence
        if mean7.count >= 3, let typ = sc.typicalMinutes {
            let avg = mean7.reduce(0, +) / Double(mean7.count)
            sentence = tr ? "Tipik süren \(Format.duration(minutes: typ, lang)); son 7 gecenin ortalaması \(Format.duration(minutes: avg, lang))."
                          : "Your typical night is \(Format.duration(minutes: typ, lang)); the last 7 averaged \(Format.duration(minutes: avg, lang))."
        }
        return SleepDetail(
            date: Format.shortDate(todayStart, lang), subtitle: subtitle, title: tr ? "Uyku" : "Sleep",
            durationLabel: tr ? "Uyku süresi" : "Sleep duration",
            duration: sc.minutesAsleep.map { Format.hoursMinutes($0) }, unit: tr ? "sa" : "h", word: word, sentence: sentence,
            scale: [0, 1], scaleValue: sc.minutesAsleep.map(onScale),
            scaleBand: sc.typicalMinutes.map { [onScale($0 - Today.usualSleepMinutes), onScale($0 + Today.usualSleepMinutes)] },
            scaleLabels: tr ? ["5 sa", "7 sa", "9 sa"] : ["5 h", "7 h", "9 h"],
            facts: facts,
            stagesTitle: tr ? "Evreler" : "Stages", stagesTag: tr ? "bilgi için · skora girmez" : "for information · not scored",
            stages: t.sleepTile.stages, stageRows: stageRows,
            stagesNote: tr ? "Saatlerin evre ayırımı sınırlı doğrulukta; evreler bilgi olarak gösterilir."
                           : "Watches tell stages apart with limited accuracy; stages are shown for information.",
            windowsTitle: tr ? "Son 14 gece" : "Last 14 nights",
            windowsLegend: tr ? ["uyku", "yatış aralığın"] : ["sleep", "bedtime window"],
            windows: windows, bedtime: bedtime,
            windowsLabels: ["18", "00", "06", "12"],
            windowsNote: windowsNote,
            vitalsTitle: tr ? "Gece vitalleri" : "Night vitals", vitals: t.vitals.text,
            howTitle: tr ? "Nasıl hesaplanıyor?" : "How is this calculated?",
            how: tr ? "Ana uyku, uyanıklık hariç. Tipik süre son 90 gecenin ortancası; şekerlemeler ayrı sayılır."
                    : "Main sleep, awake time excluded. Typical is the median of the last 90 nights; naps count separately.",
            windowTips: windowTips, windowDates: nightLabels, stageTips: stageTips, blocks: blocks, ticks: ticks,
            stagesSummary: stagesSummary, sharesSummary: sharesSummary,
            dialCenter: sc.regularity14.map { "SRI " + Format.number($0, lang) },
            dialCenterLabel: sc.regularity14 == nil ? nil : (tr ? "düzen · 14 gün" : "regularity · 14 days"),
            dialSummary: onsetHalf.map { a in
                let wake = wakeHalf.map { tr ? ", uyanış \($0)" : ", waking \($0)" } ?? ""
                return tr ? "Son 14 gecenin uyku saatleri 24 saatlik kadranda; gecelerin yarısında dalış \(a)\(wake)."
                          : "The last 14 nights on a 24-hour dial; on half the nights asleep \(a)\(wake)."
            },
            lanes: tr ? ["Uyanık", "REM", "Çekirdek", "Derin"] : ["Awake", "REM", "Core", "Deep"],
            onset: e.map { Format.clock($0.onset) }, wake: e.map { Format.clock($0.wake) },
            dialTitle: tr ? "Düzen · 24 saat" : "Regularity · 24 hours",
            dialLegend: firstShown.map { k in
                let first = nightLabels[k]
                return tr ? "içten dışa: \(first) → dün gece" : "inside out: \(first) → last night"
            },
            dialFacts: dialFacts,
            dialNote: dialFacts.isEmpty ? (tr ? "Kadran en az 5 geceyle dolar." : "The dial fills after 5 nights.")
                                        : (tr ? "Saatler son 14 gecenin ortadaki yarısı; halkalar aynı saatlerde üst üste bindikçe düzen artar."
                                              : "Times are the middle half of the last 14 nights; the more the rings overlap, the more regular."))
    }

    // MARK: - Vitals

    static func vitals(_ p: Pipeline, _ s: Snapshot, todayStart: Int, day d: Int, _ lang: Language) -> VitalsDetail {
        let tr = lang == .tr
        let m = s.monitor
        let inside = m.vitals - (m.out ?? 0)
        let sentence: String
        if m.vitals == 0 {
            sentence = tr ? "Dün geceden vital yok." : "No vitals from last night."
        } else if inside == m.vitals {
            sentence = tr ? "\(Self.countWord(m.vitals)) vitalin \(Self.countPossessive(m.vitals)) alışılmış aralığında."
                          : "All \(m.vitals) vitals are in their usual range."
        } else {
            sentence = tr ? "\(m.vitals) vitalin \(Format.trPossessive(inside)) alışılmış aralığında." : "\(inside) of \(m.vitals) vitals are in their usual range."
        }
        let flagged = m.flag == true
        let out = m.outside.count
        let flag = flagged ? (tr ? "İşaret: \(Format.trPossessive(out)) alışılmışın dışında" : "Flag: \(out) outside usual")
                           : (tr ? "İşaret yok" : "No flag")
        let drift = m.changing.map { v -> String in
            let up = (m.drift[v] ?? 0) > 0
            let name = Words.vital(v, lang)
            let cap = name.prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + name.dropFirst()
            return tr ? "\(cap) 4 haftadır \(up ? "yukarı" : "aşağı") kayıyor" : "\(cap) drifting \(up ? "up" : "down") for 4 weeks"
        }
        // Each vital over 30 nights against tonight's range.
        let nights = Array((d - 29)...d)
        let nightLabels = Series.dates(nights, day: d, todayStart: todayStart, lang)
        let series: [Monitor.Vital: [Double?]] = [
            .sleepHR: nights.map { $0 >= 0 ? p.nightTable[$0]?.hrTrim : nil },
            .hrv: nights.map { $0 >= 0 ? p.nightTable[$0]?.lnNorm : nil },
            .resp: nights.map { $0 >= 0 ? p.nightTable[$0]?.resp : nil },
            .wtemp: nights.map { $0 >= 0 ? p.nightTable[$0]?.wtemp : nil },
            .spo2: nights.map { $0 >= 0 ? p.nightTable[$0]?.spo2 : nil },
            .dayRHR: nights.map { $0 >= 1 ? p.daytime.dayRHR[$0 - 1] : nil }]
        let rows: [VitalRow] = Today.vitalOrder.map { v in
            var card = m
            card.recent = series
            let tile = Today.tile(v, card, lang)
            let range = m.ranges?[v]
            func shown(_ x: Double) -> Double {
                switch v {
                case .hrv: return Foundation.exp(x)
                case .spo2: return x * 100
                case .wtemp: return range.map { x - ($0.lowerBound + $0.upperBound) / 2 } ?? x
                default: return x
                }
            }
            let values = (series[v] ?? []).map { $0.map(shown) }
            let band = range.map { (shown($0.lowerBound), shown($0.upperBound)) }
            let digits = v == .resp || v == .wtemp ? 1 : 0
            var note = ""
            if let b = band {
                note = (tr ? "alışılmış " : "usual ") + Format.number(b.0, decimals: digits, signed: v == .wtemp, lang) + " / "
                    + Format.number(b.1, decimals: digits, signed: v == .wtemp, lang)
                if m.outside.contains(v) { note += tr ? " · dışarıda" : " · outside" }
            } else {
                note = tr ? "aralık oluşuyor" : "range forming"
            }
            let show = { (x: Double) -> String in
                let text = Format.number(x, decimals: digits, signed: v == .wtemp && band != nil, lang)
                return tile.unit.isEmpty ? text : text + " " + tile.unit
            }
            return VitalRow(label: tile.label, value: tile.value, unit: tile.unit,
                            series: Series.make(values, band: band, labels: nightLabels, show: show,
                                                latest: tr ? "Dün gece" : "Last night", lang),
                            note: note)
        }
        return VitalsDetail(
            date: Format.shortDate(todayStart, lang), title: tr ? "Gece vitalleri" : "Night vitals",
            subtitle: tr ? "Dün gece · son 30 gece" : "Last night · last 30 nights",
            sentence: sentence, flag: flag, flagged: flagged, flagNote: flagged ? Today.flagNote(lang) : nil, drift: drift, rows: rows,
            note: tr ? "Bant son 28 gecenin alışılmış aralığı. En az iki vital kötü yönde 2 yayılım dışına çıkarsa burada işaret görürsün; bildirim gönderilmez. \"Kayıyor\": son 28 gece, önceki 90 geceden 1 yayılımdan fazla ayrı."
                     : "The band is the usual range of the last 28 nights. If at least two vitals go 2 spreads out in their bad direction you'll see a flag here; no notification is sent. \"Drifting\": the last 28 nights differ from the 90 before by more than 1 spread.")
    }

    /// "Altı" and "altısı": the design writes the count of vitals in words.
    static func countWord(_ n: Int) -> String { ["Sıfır", "Bir", "İki", "Üç", "Dört", "Beş", "Altı"][min(max(n, 0), 6)] }
    static func countPossessive(_ n: Int) -> String { ["sıfırı", "biri", "ikisi", "üçü", "dördü", "beşi", "altısı"][min(max(n, 0), 6)] }
}
