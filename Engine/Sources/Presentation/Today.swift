import Foundation
import Engine

/// The Today screen, top to bottom (design: "Bugün"): date and last update, the morning sentence,
/// then Recovery, Sleep, Load, the night vitals and the daytime card, and context lines. Every text
/// in Turkish or English; values are formatted, words come before numbers, no score or percentage.
public struct Today: Sendable, Codable {
    /// One Recovery input as a chip: value with its unit, the usual range, where tonight sits.
    public struct Chip: Sendable, Codable, Equatable {
        public let input: Recovery.Input
        public let name: String
        public let value: String?
        public let unit: String
        public let usual: String?
        public let zone: Words.Zone?
        public let missing: Bool
        /// Where tonight sits on the chip's small scale (−3…3 spreads as 0…1); the usual range is its middle third.
        public let dot: Double?
        public let banded: Bool
        /// The usual range's two ends as written ("44", "56"), for a row that labels them.
        public var low: String? = nil
        public var high: String? = nil
    }

    public struct RecoveryCard: Sendable, Codable {
        public let state: Recovery.Status
        public let word: String
        /// Position on the arc, −3…3 (nil: nothing to place).
        public let position: Double?
        public let zone: Words.Zone?
        public let evidence: String
        public let chips: [Chip]
        /// Under the chips in the uncommon states (design B_States): no data, calibrating, an input missing.
        public var note: String? = nil
        /// Calibrating: nights in the range so far, of the 14 it needs (the progress dots), and the same in words.
        public var progress: Int? = nil
        public var progressText: String? = nil
        /// No data: which other parts still work ("Gün içi çalışıyor", "Uyku boş").
        public var parts: [Part]? = nil

        public struct Part: Sendable, Codable, Equatable {
            public let text: String
            public let works: Bool
        }
    }

    public struct SleepCard: Sendable, Codable {
        public let state: Sleep.Status
        public let duration: String?
        public let typical: String?
        public let sentence: String
    }

    public struct LoadCard: Sendable, Codable {
        public let state: Load.Status
        public let today: String?
        public let todayRange: String?
        public let week: String?
        public let advice: String?
    }

    public struct Line: Sendable, Codable {
        public let text: String
        /// Draw attention (orange, always with the text).
        public let attention: Bool
    }

    public let date: String
    public let updated: String?
    public let sentence: String
    public let recovery: RecoveryCard
    public let sleep: SleepCard
    public let load: LoadCard
    public let vitals: Line
    public let daytime: Line
    public let context: [String]
    // The design's header and cards.
    public let title: String
    /// "Pazartesi, 7 Aralık · 16:05".
    public let dateLine: String
    public let hero: Hero
    public let sleepTile: SleepTile
    public let loadTile: LoadTile
    public let day: DayCard
    public let night: NightCard

    /// `firstDay` numbers the snapshot's day; `updatedAt` is the wall-clock time of the last update. `workouts`
    /// and last night's `stages` come from outside the snapshot (the ledger keeps workouts, never samples).
    /// `daysAgo`: an earlier day opened from the day pill (titled "Dün" or by its date).
    public init(_ s: Snapshot, firstDay: Int, updatedAt: Int? = nil, workouts: [RawData.WorkoutRecord] = [],
                stages: [Nights.Span]? = nil, daysAgo: Int = 0, _ lang: Language) {
        let tr = lang == .tr
        let todayStart = firstDay + s.day * 86_400
        date = Format.longDate(todayStart, lang)
        updated = updatedAt.map { (tr ? "güncellendi " : "updated ") + Format.clock($0) }
        switch daysAgo {
        case 0: title = tr ? "Bugün" : "Today"
        case 1: title = tr ? "Dün" : "Yesterday"
        default: title = Format.dayMonth(todayStart, lang)
        }
        dateLine = updatedAt.map { Format.dateTime($0, lang) } ?? date
        hero = Self.hero(s, past: daysAgo > 0, lang)
        sleepTile = Self.sleepTile(s.sleep, stages: stages, lang)
        loadTile = Self.loadTile(s.load, todayStart: todayStart, lang)
        day = Self.dayCard(s.daytime, workouts: workouts, todayStart: todayStart, now: updatedAt, lang)
        night = Self.nightCard(s.monitor, lang)
        var recovery = Self.recovery(s.recovery, lang)
        if recovery.state == .noData {
            // What still works without last night (design B_States).
            func part(_ tr: String, _ en: String, _ works: Bool) -> RecoveryCard.Part {
                RecoveryCard.Part(text: lang == .tr ? tr + (works ? " çalışıyor" : " boş") : en + (works ? " working" : " empty"), works: works)
            }
            recovery.parts = [part("Gün içi", "Daytime", s.daytime.state != .noData), part("Yük", "Load", s.load.state != .noData),
                              part("Uyku", "Sleep", s.sleep.state != .noData), part("Gece vitalleri", "Night vitals", s.monitor.vitals > 0)]
        }
        self.recovery = recovery
        sleep = Self.sleep(s.sleep, lang)
        load = Self.load(s.load, lang)
        vitals = Self.vitals(s.monitor, lang)
        daytime = Self.daytime(s.daytime, lang)
        sentence = Self.sentence(s, lang)
        var context: [String] = []
        if s.recovery.eveningContext == true {
            context.append(tr ? "Akşam nabzın uykudan önceki 4 saatte, dururken alışılmışın üstündeydi."
                              : "Your heart rate at rest was above usual in the 4 hours before sleep.")
        }
        self.context = context
    }

    // MARK: - Recovery

    static let chipOrder: [Recovery.Input] = [.hrv, .sleepHR, .resp, .wtemp]

    static func recovery(_ r: Snapshot.RecoveryCard, _ lang: Language) -> RecoveryCard {
        let tr = lang == .tr
        let chips = chipOrder.map { chip($0, r.readings[$0], lang) }
        switch r.state {
        case .noData:
            return RecoveryCard(state: r.state, word: Words.noData(lang), position: nil, zone: nil,
                                evidence: tr ? "Dün gece uyku nabzı ölçülmedi" : "No sleeping heart rate last night", chips: chips,
                                note: tr ? "Bu sabahın kartı boş kalır; geçmiş günler ve aralıklar etkilenmez."
                                         : "This morning's card stays empty; past days and ranges are not affected.")
        case .calibrating:
            // From the 5th night the position is drawn as provisional on a dashed band; the word waits for night 14.
            let n = min(r.rangeNights, Baseline.minReady)
            let position = r.value.map { min(max($0, -3), 3) }
            return RecoveryCard(state: r.state, word: Words.calibrating(lang), position: position, zone: nil,
                                evidence: position != nil ? (tr ? "Konum geçici, kelime yok" : "Position provisional, no word yet")
                                                          : (tr ? "Konum \(Baseline.minShow). gecede gelir" : "The position comes on night \(Baseline.minShow)"),
                                chips: chips,
                                note: tr ? "Kesik bant geçici aralık. En az \(Baseline.minShow) geceyle çizilir, \(Baseline.minReady). gecede oturur ve kelime gelir."
                                         : "The dashed band is a provisional range. It's drawn from \(Baseline.minShow) nights, settles on night \(Baseline.minReady) and the word comes.",
                                progress: n,
                                progressText: tr ? "\(Baseline.minReady) gecenin \(Format.trPossessive(n))" : "\(n) of \(Baseline.minReady) nights")
        case .partial, .full:
            let position = r.value.map { min(max($0, -3), 3) }
            let range = min(r.rangeNights, Recovery.baselineWindow)
            let evidence = tr ? "4 girdinin \(Format.trPossessive(r.inputs)) · \(range) gecelik aralık"
                              : "\(r.inputs) of 4 inputs · \(range)-night range"
            return RecoveryCard(state: r.state, word: Words.level(r.level, lang), position: position,
                                zone: position.map { Words.zone($0) }, evidence: evidence, chips: chips,
                                note: missingNote(r, lang))
        }
    }

    /// Which input is missing tonight and why; the result comes from the rest.
    static func missingNote(_ r: Snapshot.RecoveryCard, _ lang: Language) -> String? {
        let tr = lang == .tr
        let missing = chipOrder.filter { r.readings[$0]?.z == nil }
        guard !missing.isEmpty, r.inputs > 0 else { return nil }
        let rest = ["", "bir", "iki", "üç"][min(r.inputs, 3)]
        var parts: [String] = []
        for i in missing {
            let name = Words.input(i, lang)
            let unready = r.inputStates[i] == .noBaseline || r.inputStates[i] == .calibrating
            if unready {
                parts.append(tr ? "\(name) için aralık henüz oturmadı." : "\(name)'s range hasn't settled yet.")
            } else if i == .hrv {
                parts.append(tr ? "HRV için gecede en az \(Int(Recovery.windowsMin)) ölçüm penceresi gerekir; dün gece yeterli değildi."
                                : "HRV needs at least \(Int(Recovery.windowsMin)) measurement windows a night; last night had too few.")
            } else {
                parts.append(tr ? "\(name) dün gece ölçülmedi." : "\(name) wasn't measured last night.")
            }
        }
        parts.append(tr ? "Sonuç kalan \(rest) girdiden." : "The result uses the other \(r.inputs).")
        return parts.joined(separator: " ")
    }

    static func chip(_ i: Recovery.Input, _ reading: Snapshot.Reading?, _ lang: Language) -> Chip {
        let units: [Recovery.Input: (tr: String, en: String)] = [.sleepHR: ("atım/dk", "bpm"), .hrv: ("ms", "ms"),
                                                                 .resp: ("/dk", "/min"), .wtemp: ("°C", "°C")]
        let unit = lang == .tr ? units[i]!.tr : units[i]!.en
        guard let r = reading, let v = r.value else {
            return Chip(input: i, name: Words.input(i, lang), value: nil, unit: unit, usual: nil, zone: nil, missing: true, dot: nil,
                        banded: false)
        }
        // Health gives wrist temperature in degrees; like Apple's own view it reads as the difference from the
        // person's center (the middle of the usual range), and as degrees until that range exists.
        let center: Double? = i == .wtemp ? r.low.flatMap { lo in r.high.map { hi in (lo + hi) / 2 } } : nil
        func show(_ x: Double) -> String {
            switch i {
            case .sleepHR: return Format.number(x, lang)
            case .hrv: return Format.number(Foundation.exp(x), lang)
            case .resp: return Format.number(x, decimals: 1, lang)
            case .wtemp:
                if let c = center { return Format.number(x - c, decimals: 1, signed: true, lang) }
                return Format.number(x, decimals: 1, lang)
            }
        }
        var usual: String?
        if let lo = r.low, let hi = r.high {
            let range = i == .wtemp ? "\(show(lo)) / \(show(hi))" : "\(show(lo))–\(show(hi))"
            usual = (lang == .tr ? "alışılmış " : "usual ") + range
        }
        return Chip(input: i, name: Words.input(i, lang), value: show(v), unit: unit, usual: usual,
                    zone: r.z.map { Words.zone($0) }, missing: false, dot: r.z.map { (min(max($0, -3), 3) + 3) / 6 },
                    banded: r.low != nil && r.high != nil, low: r.low.map(show), high: r.high.map(show))
    }

    // MARK: - Sleep

    static let nearMinutes = 5.0

    static func sleep(_ s: Snapshot.SleepCard, _ lang: Language) -> SleepCard {
        let tr = lang == .tr
        guard let m = s.minutesAsleep else {
            return SleepCard(state: s.state, duration: nil, typical: nil,
                             sentence: tr ? "Dün gece ana uyku yok." : "No main sleep last night.")
        }
        let d = Format.duration(minutes: m, lang)
        var sentence = tr ? "Dün gece \(d)." : "\(d) last night."
        if let b = s.balance7 {
            let n = Format.duration(minutes: abs(b), lang)
            if abs(b) < nearMinutes {
                sentence += tr ? " Son 7 gece tipik sürene yakın." : " The last 7 nights were close to your typical."
            } else {
                sentence += tr ? " Son 7 gece tipik sürenin \(n) \(b < 0 ? "altında" : "üstünde")."
                               : " The last 7 nights ran \(n) \(b < 0 ? "below" : "above") your typical."
            }
        }
        return SleepCard(state: s.state, duration: d,
                         typical: s.typicalMinutes.map { (tr ? "tipik " : "typical ") + Format.hoursMinutes($0) }, sentence: sentence)
    }

    // MARK: - Load

    static func load(_ l: Snapshot.LoadCard, _ lang: Language) -> LoadCard {
        let tr = lang == .tr
        guard l.state != .noData else {
            return LoadCard(state: l.state, today: nil, todayRange: nil, week: tr ? "Bugün nabız kaydı yok." : "No heart rate today.", advice: nil)
        }
        let today = l.today.map { tr ? "Bugün şu ana kadar \(Format.number($0, lang))" : "\(Format.number($0, lang)) so far today" }
        var range: String?, advice: String?, week: String?
        if let lo = l.todayLow, let hi = l.todayHigh {
            let r = "\(Format.number(lo, lang))–\(Format.number(hi, lang))"
            range = tr ? "bugünün aralığı \(r)" : "today's range \(r)"
            if hi <= 0 {
                advice = tr ? "Haftan alışılmış aralığının üstünde; bugün hafif bir gün onu geri getirir."
                            : "Your week is above its usual range; a light day brings it back."
            } else {
                advice = tr ? "Haftayı alışılmış aralığında tutmak için bugün \(r) arası yük yeterli."
                            : "Anything from \(Format.number(lo, lang)) to \(Format.number(hi, lang)) today keeps your week in its usual range."
            }
        }
        if let w = l.week, let lo = l.bandLow, let hi = l.bandHigh {
            week = tr ? "7 günlük yük \(Format.number(w, lang)); alışılmış aralık \(Format.number(lo, lang)) ile \(Format.number(hi, lang)) arası"
                      : "7-day load \(Format.number(w, lang)); usual range \(Format.number(lo, lang)) to \(Format.number(hi, lang))"
        } else if l.state == .calibrating {
            week = tr ? "Alışılmış haftan oluşuyor." : "Your usual week is forming."
        }
        return LoadCard(state: l.state, today: today, todayRange: range, week: week, advice: advice)
    }

    // MARK: - Vitals and daytime

    static func vitals(_ m: Snapshot.MonitorCard, _ lang: Language) -> Line {
        let tr = lang == .tr
        guard m.state != .noData else { return Line(text: Words.noData(lang), attention: false) }
        if m.flag == true {
            let names = m.outside.map { Words.vital($0, lang) }.joined(separator: ", ")
            return Line(text: tr ? "\(m.outside.count) vital alışılmışın dışında: \(names)"
                                 : "\(m.outside.count) vitals outside usual: \(names)", attention: true)
        }
        let inside = m.vitals - (m.out ?? 0)
        var text = tr ? "\(inside)/\(m.vitals) alışılmış" : "\(inside)/\(m.vitals) usual"
        for v in m.changing {
            let up = (m.drift[v] ?? 0) > 0
            text += " · " + Words.vital(v, lang) + (tr ? (up ? " yukarı kayıyor" : " aşağı kayıyor") : (up ? " drifting up" : " drifting down"))
        }
        return Line(text: text, attention: false)
    }

    static func daytime(_ d: Snapshot.DaytimeCard, _ lang: Language) -> Line {
        let tr = lang == .tr
        guard let v = d.restingHR else {
            // With a watch the value forms through the day: it needs enough still readings first.
            if d.still == .none { return Line(text: Words.noData(lang), attention: false) }
            return Line(text: tr ? "Bugün henüz oluşmadı; gün içinde dolar." : "Not ready yet today; fills in through the day.",
                        attention: false)
        }
        var text = tr ? "gündüz değeri \(Format.number(v, lang)) atım/dk" : "daytime value \(Format.number(v, lang)) bpm"
        if let e = d.stripEpisodes, e > 0 {
            text += tr ? " · \(e) kez alışılmışın üstünde" : " · above usual \(e) time\(e == 1 ? "" : "s")"
        }
        return Line(text: text, attention: false)
    }

    // MARK: - The morning sentence

    static let typicalNearMinutes = 10.0

    static func sentence(_ s: Snapshot, _ lang: Language) -> String { sentence(s.recovery, s.sleep, lang) }

    static func sentence(_ r: Snapshot.RecoveryCard, _ sleep: Snapshot.SleepCard, _ lang: Language) -> String {
        let tr = lang == .tr
        switch r.state {
        case .noData:
            return tr ? "Dün geceden veri yok." : "No data from last night."
        case .calibrating:
            let n = min(r.rangeNights, Baseline.minReady)
            return tr ? "Kişisel aralıkların oluşuyor: \(Baseline.minReady) gecenin \(Format.trPossessive(n))."
                      : "Your personal ranges are forming: \(n) of \(Baseline.minReady) nights."
        case .partial, .full:
            break
        }
        func place(_ i: Recovery.Input) -> Int? {
            guard let z = r.readings[i]?.z else { return nil }
            return z >= 1 ? 1 : (z <= -1 ? -1 : 0)
        }
        let hr = place(.sleepHR), hrv = place(.hrv)
        var first: String
        if hr == 0 && hrv == 0 {
            first = tr ? "Uyku nabzın ve HRV’n alışılmış aralığında." : "Your sleeping heart rate and HRV are in their usual range."
        } else {
            func trPart(_ subject: String, _ p: Int?) -> String {
                switch p {
                case 0: return "\(subject) alışılmış aralığında"
                case 1: return "\(subject) alışılmışın üstünde"
                case -1: return "\(subject) alışılmışın altında"
                default: return "\(subject) ölçülmedi"
                }
            }
            func enPart(_ subject: String, _ p: Int?, _ own: String) -> String {
                switch p {
                case 0: return "\(subject) is in \(own) usual range"
                case 1: return "\(subject) is above usual"
                case -1: return "\(subject) is below usual"
                default: return "\(subject) wasn't measured"
                }
            }
            first = tr ? "\(trPart("Uyku nabzın", hr)), \(trPart(hrv == nil ? "HRV" : "HRV’n", hrv))."
                       : "\(enPart("Your sleeping heart rate", hr, "its")); \(enPart(hrv == nil ? "HRV" : "your HRV", hrv, "its"))."
        }
        guard let m = sleep.minutesAsleep, let t = sleep.typicalMinutes else { return first }
        let diff = m - t, n = Int(abs(diff).rounded())
        let second: String
        if abs(diff) < typicalNearMinutes {
            second = tr ? "Dün gece tipik süren kadar uyudun." : "You slept about as long as on a typical night."
        } else if diff < 0 {
            second = tr ? "Dün gece tipik sürenden \(n) dakika kısa uyudun." : "You slept \(n) minutes less than on a typical night."
        } else {
            second = tr ? "Dün gece tipik sürenden \(n) dakika uzun uyudun." : "You slept \(n) minutes more than on a typical night."
        }
        return first + " " + second
    }
}
