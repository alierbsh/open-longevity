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
    }

    public struct NightCurve: Sendable, Codable, Equatable {
        /// Minutes after onset as a share of the night, and heart rate on the chart's scale (0 bottom … 1 top).
        public let points: [[Double]]
        /// Deep-sleep stretches as shares of the night.
        public let deep: [[Double]]
        public let summary: String
        public let onset: String
        public let wake: String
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
    }

    // MARK: Sleep

    public struct StageRow: Sendable, Codable, Equatable {
        public let name: String
        public let duration: String
        public let share: String
        public let stage: RawData.Stage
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

    public init(_ p: Pipeline, snapshot s: Snapshot, today: Today, trends: TrendsPage, firstDay: Int, day d: Int,
                workouts: [RawData.WorkoutRecord], stages: [Nights.Span]?, night: Nights.Curve?, updatedAt: Int?, _ lang: Language) {
        let todayStart = firstDay + d * 86_400
        recovery = Self.recovery(p, s, today: today, trends: trends, todayStart: todayStart, day: d, stages: stages, night: night, lang)
        sleep = Self.sleep(p, s, today: today, todayStart: todayStart, day: d, stages: stages, lang)
        vitals = Self.vitals(p, s, todayStart: todayStart, day: d, lang)
        load = Self.load(p, s, today: today, todayStart: todayStart, day: d, workouts: workouts, lang)
        daytime = Self.daytime(p, s, today: today, todayStart: todayStart, day: d, updatedAt: updatedAt, lang)
    }

    // MARK: - Recovery

    static func recovery(_ p: Pipeline, _ s: Snapshot, today t: Today, trends: TrendsPage, todayStart: Int, day d: Int,
                         stages: [Nights.Span]?, night: Nights.Curve?, _ lang: Language) -> RecoveryDetail {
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
            return InputRow(name: Words.input(i, lang), value: chip?.value, unit: chip?.unit ?? "", range: chip?.usual,
                            tag: chip?.zone.map { Words.zone($0, lang) }, zone: chip?.zone, series: Series.make(shown, band: band))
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
                               onset: Format.clock(night.onset), wake: Format.clock(night.wake))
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
        let monthSeries = Series.make(month.map(\.value), band: (-1, 1), pad: 0.05)
        let monthMean = Series.make(month.map(\.mean), band: (-1, 1), pad: 0.05)

        return RecoveryDetail(
            date: Format.shortDate(todayStart, lang),
            subtitle: tr ? "Bu sabah · dün gecenin ana uykusundan" : "This morning · from last night's main sleep",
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
                    : "Four overnight values, compared with your last 28 nights. Not with your age or a population average.")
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
        let onsets = windows.compactMap { $0?.from }.sorted()
        var bedtime: Window?
        if onsets.count >= 5 {
            let mid = onsets[onsets.count / 2]
            bedtime = Window(from: mid - 0.5, to: mid + 0.5)
        }
        let windowsNote: String
        if let b = bedtime {
            func clock(_ h: Double) -> String { Format.clock(Int(((h + 18).truncatingRemainder(dividingBy: 24)) * 3600)) }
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
                    : "Main sleep, awake time excluded. Typical is the median of the last 90 nights; naps count separately.")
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
            var note = ""
            if let b = band {
                let digits = v == .resp || v == .wtemp ? 1 : 0
                note = (tr ? "alışılmış " : "usual ") + Format.number(b.0, decimals: digits, signed: v == .wtemp, lang) + " / "
                    + Format.number(b.1, decimals: digits, signed: v == .wtemp, lang)
                if m.outside.contains(v) { note += tr ? " · dışarıda" : " · outside" }
            } else {
                note = tr ? "aralık oluşuyor" : "range forming"
            }
            return VitalRow(label: tile.label, value: tile.value, unit: tile.unit, series: Series.make(values, band: band), note: note)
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
