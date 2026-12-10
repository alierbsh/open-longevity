import Engine

/// Trends' "seen together": for each habit, what passed the filter in the words of research/12
/// ("seen together", never "causes"), or that it is not clear yet and how many nights are missing.
public struct TrendsPage: Sendable, Codable {
    public struct Habit: Sendable, Codable, Equatable {
        public let habit: Effects.Habit
        public let name: String
        /// One sentence per finding that passed the filter.
        public let findings: [String]
        /// "Not clear yet" with what is missing, when nothing passed.
        public let pending: String?
    }

    public let habits: [Habit]
    /// Shown under the findings.
    public let note: String
    // The design's screen.
    public let title: String
    public let metrics: [Metric]
    public let periods: [Period]
    public let chartNote: String
    public let changesTitle: String
    public let changes: [Change]
    public let noChange: String
    public let effectsTitle: String
    public let worse: String
    public let better: String
    public let effects: [EffectRow]
    public let effectsNote: String
    /// Today's midnight (wall-clock seconds), for the charts' dates.
    public let todayStart: Int?

    /// `pipeline` and `day` add the metric charts; `monitor` (today's) what changed in the last four weeks.
    public init(_ results: [Effects.Result], pipeline: Pipeline? = nil, day: Int? = nil, monitor: Snapshot.MonitorCard? = nil,
                todayStart: Int? = nil, _ lang: Language) {
        let tr = lang == .tr
        self.todayStart = todayStart
        note = tr ? "Bu bir birliktelik; neden olduğunu göstermez." : "This is an association; it doesn't show cause."
        title = tr ? "Eğilimler" : "Trends"
        if let pipeline, let day { metrics = Self.metrics(pipeline, day: day, lang) } else { metrics = [] }
        periods = Self.periods(lang)
        chartNote = tr ? "Noktalar gece değerleri, parlak çizgi 7 günlük ortalama, bant alışılmış aralık. Boşluklar: saat takılmamış."
                       : "Dots are the nightly values, the bright line the 7-day average, the band the usual range. Gaps: the watch wasn't worn."
        changesTitle = tr ? "Ne değişti · son 4 hafta" : "What changed · last 4 weeks"
        changes = monitor.map { Self.changes($0, lang) } ?? []
        noChange = tr ? "Son 4 haftada belirgin bir kayma yok." : "No clear drift in the last 4 weeks."
        effectsTitle = tr ? "Birlikte görülenler" : "Seen together"
        worse = tr ? "daha kötü" : "worse"
        better = tr ? "daha iyi" : "better"
        effects = Self.effects(results, lang)
        effectsNote = tr ? "Birliktelik, neden değil. Gri olanlar henüz belli değil: aralık sıfırı kesiyor ya da gece sayısı yetmiyor."
                         : "Association, not cause. Grey ones aren't clear yet: the band crosses zero or there aren't enough nights."
        habits = Effects.Habit.allCases.map { h in
            let rows = results.filter { $0.habit == h }
            let found = rows.filter(\.shown).map { Self.sentence($0, lang) }
            var pending: String?
            if found.isEmpty {
                let more = rows.map { Swift.max($0.moreYes, $0.moreNo) }.min() ?? Effects.minNights
                let ready = rows.filter { $0.moreYes == 0 && $0.moreNo == 0 }
                let best = ready.min { ($0.p ?? 2) < ($1.p ?? 2) }
                if more > 0 {
                    pending = tr ? "henüz belli değil: \(more) gece daha" : "not clear yet: \(more) more nights"
                } else if best?.halvesAgree == false {
                    pending = tr ? "henüz belli değil: ilk ve son geceler farklı yönde" : "not clear yet: earlier and later nights point different ways"
                } else {
                    pending = tr ? "henüz belli değil: şimdilik rastlantıdan ayrılmıyor" : "not clear yet: can't be told apart from chance so far"
                }
            }
            return Habit(habit: h, name: Self.name(h, lang), findings: found, pending: pending)
        }
    }

    static func name(_ h: Effects.Habit, _ lang: Language) -> String {
        let tr = lang == .tr
        switch h {
        case .workout: return tr ? "Antrenman günü" : "Workout day"
        case .hardDay: return tr ? "Ağır gün" : "Hard day"
        case .lateWorkout: return tr ? "Geç antrenman" : "Late workout"
        case .lateBed: return tr ? "Geç yatış" : "Late bedtime"
        case .shortPreviousNight: return tr ? "Kısa önceki gece" : "Short previous night"
        case .manySteps: return tr ? "Çok adım" : "Many steps"
        case .weekend: return tr ? "Hafta sonu" : "Weekend"
        }
    }

    static func lead(_ h: Effects.Habit, _ lang: Language) -> String {
        let tr = lang == .tr
        switch h {
        case .workout: return tr ? "Antrenmanlı günlerin ardından" : "After workout days"
        case .hardDay: return tr ? "Ağır günlerin ardından" : "After hard days"
        case .lateWorkout: return tr ? "Geç antrenmanlı günlerin ardından" : "After late workouts"
        case .lateBed: return tr ? "Geç yattığın gecelerde" : "On nights you go to bed late"
        case .shortPreviousNight: return tr ? "Kısa bir gecenin ardından" : "After a short night"
        case .manySteps: return tr ? "Çok adımlı günlerin ardından" : "After high-step days"
        case .weekend: return tr ? "Hafta sonu gecelerinde" : "On weekend nights"
        }
    }

    /// Below half a spread "a little", above it "clearly".
    static let clearSpread = 0.5

    static func sentence(_ r: Effects.Result, _ lang: Language) -> String {
        let tr = lang == .tr
        let b = r.adjusted ?? 0
        let nights = tr ? " (\(r.yes) gece)." : " (\(r.yes) nights)."
        if r.outcome == .sleepMinutes {
            let m = Format.number(abs(b), lang)
            return lead(r.habit, lang) + (tr ? " uykun ortalama \(m) dk daha \(b < 0 ? "kısa" : "uzun")"
                                             : " you sleep \(m) min \(b < 0 ? "less" : "more") on average") + nights
        }
        // Every other outcome is written higher = better; sleeping heart rate turns back to its own sign.
        let up = r.outcome == .sleepHR ? b < 0 : b > 0
        let size = abs(b) < clearSpread ? (tr ? "biraz" : "a little") : (tr ? "belirgin şekilde" : "clearly")
        let (subjectTR, subjectEN) : (String, String) = {
            switch r.outcome {
            case .recovery: return ("toparlanman", "your recovery runs")
            case .sleepHR: return ("gece nabzın", "your sleeping heart rate runs")
            case .hrv: return ("HRV’n", "your HRV runs")
            case .sleepMinutes: return ("", "")
            }
        }()
        return lead(r.habit, lang) + (tr ? " \(subjectTR) alışılmışının \(size) \(up ? "üstünde" : "altında")"
                                         : " \(subjectEN) \(size) \(up ? "above" : "below") usual") + nights
    }
}

extension TrendsPage {
    /// "8 Eyl" / "Sep 8": the date `daysAgo` days before today.
    public func date(daysAgo: Int, _ lang: Language) -> String? {
        todayStart.map { Format.dayMonth($0 - daysAgo * 86_400, lang) }
    }
}
