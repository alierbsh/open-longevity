import Engine
import Foundation

/// Today's hero and rows: the last nights against the person's usual range. The band of light is the range, the
/// thin trail the nights, the lens one night. Every night carries its own words and rows, so the lens moves across
/// them without waiting for a page.
public struct Trail: Sendable, Codable, Equatable {
    /// One row: a value on a line with the usual range marked on it.
    public struct Measure: Sendable, Codable, Equatable, Identifiable {
        public enum Kind: String, Sendable, Codable { case hrv, sleepHR, resp, wtemp, sleep, load }

        public let kind: Kind
        public let name: String
        /// "59", "7:48", "−0,1"; nil when nothing was measured.
        public let value: String?
        public let unit: String
        /// "alışılmış", "alışılmışın üstünde", "tipiğinden uzun", "hafif hafta"; or why there is no place to show.
        public let word: String
        /// −1 under the usual range, 0 inside, 1 over; nil without a range or a value.
        public let side: Int?
        /// Where the value sits on the row's line, 0…1.
        public let dot: Double?
        /// The usual range on the row's line (0…1) and its two ends as written; nil while it forms.
        public let bandFrom: Double?
        public let bandTo: Double?
        public let low: String?
        public let high: String?

        public var id: String { kind.rawValue }

        /// The whole row in a sentence, for VoiceOver.
        public func spoken(_ lang: Language) -> String {
            var out = name
            if let value { out += " " + value + (unit.isEmpty ? "" : " " + unit) }
            out += ", " + word + "."
            if let low, let high { out += lang == .tr ? " Alışılmış aralık \(low) ile \(high) arası." : " Usual range \(low) to \(high)." }
            return out
        }
    }

    public struct Night: Sendable, Codable, Equatable {
        /// The pipeline's day.
        public let day: Int
        public let daysAgo: Int
        /// Recovery's composite, clipped to ±3: 0 the middle of the usual range, ±1 its edges. Nil without one.
        public let position: Double?
        /// Calibrating: the place is drawn, the word waits.
        public let provisional: Bool
        public let level: Int?
        /// "Cuma, 11 Aralık".
        public let date: String
        /// "dün gece", "4 gece önce".
        public let when: String
        /// "Her zamanki gibisin", "Alışılmışın altındaydın".
        public let headline: String
        /// That morning's sentence.
        public let sentence: String
        public let measures: [Measure]
    }

    /// Under the hero, for last night when it sat outside the usual range: what that can come from, how often it
    /// happens to this person, and when it is worth attention. A separate block: the morning's sentence says what
    /// was measured, this says how to read it.
    public struct Meaning: Sendable, Codable, Equatable {
        public let title: String
        public let lines: [String]
    }

    /// Nights on the trail.
    public static let count = 14
    /// The nights "how often" counts over, and the fewest of them with a word before it is said.
    public static let meaningNights = 28
    public static let meaningFewest = 14

    /// Oldest first; the last is the newest day.
    public let nights: [Night]
    public let kicker: String
    public let bandLabel: String
    public let hint: String
    public let back: String
    public let nightTitle: String
    public let nightNote: String
    public let restTitle: String
    public let restNote: String
    /// Nil on a usual night, without a word for the night, and on a board saved before it.
    public var meaning: Meaning? = nil

    public init(_ p: Pipeline, firstDay: Int, day: Int, _ lang: Language) {
        let tr = lang == .tr
        nights = (max(0, day - Self.count + 1)...day).map { d in
            let r = p.recoveryCard(on: d), s = p.sleepCard(on: d), l = p.loadCard(on: d)
            let ago = day - d
            let worded = r.state == .partial || r.state == .full
            return Night(day: d, daysAgo: ago,
                         position: r.state == .noData ? nil : r.value.map { min(max($0, -3), 3) },
                         provisional: r.state == .calibrating, level: worded ? r.level : nil,
                         date: Format.longDate(firstDay + d * 86_400, lang),
                         when: ago == 0 ? (tr ? "dün gece" : "last night") : (tr ? "\(ago + 1) gece önce" : "\(ago + 1) nights ago"),
                         headline: Self.headline(r.state, level: r.level, past: ago > 0, lang),
                         sentence: Today.sentence(r, s, lang),
                         measures: Today.chipOrder.map { Self.measure(Today.chip($0, r.readings[$0], lang), lang) }
                             + [Self.sleep(s, lang), Self.load(l, lang)])
        }
        kicker = tr ? "Toparlanma" : "Recovery"
        bandLabel = tr ? "alışılmış aralığın" : "your usual range"
        hint = tr ? "merceği geri sürükle" : "drag the lens back"
        back = tr ? "Bugüne dön" : "Back to today"
        nightTitle = tr ? "Gecenin ölçüleri" : "The night's measures"
        nightNote = tr ? "Her çizgi kendi son 28 gecene göre. Kalın parça alışılmış aralığın."
                       : "Each line is against your own last 28 nights. The thick part is your usual range."
        restTitle = tr ? "Uyku ve yük" : "Sleep and load"
        restNote = tr ? "Uyku kendi tipik sürene, yük alışılmış haftana göre." : "Sleep against your typical night, load against your usual week."
        meaning = Self.meaning(p, day: day, lang)
    }

    /// The levels of the nights that have a word, over the days ending `d`.
    static func levels(_ p: Pipeline, ending d: Int, nights: Int) -> [Int] {
        (max(0, d - nights + 1)...d).compactMap { k in
            guard p.recovery.indices.contains(k) else { return nil }
            let r = p.recovery[k]
            return r.status == .partial || r.status == .full ? r.level : nil
        }
    }

    static func meaning(_ p: Pipeline, day d: Int, _ lang: Language) -> Meaning? {
        guard p.recovery.indices.contains(d) else { return nil }
        let r = p.recovery[d]
        guard r.status == .partial || r.status == .full, let level = r.level, level != 0 else { return nil }
        return meaning(level: level, window: levels(p, ending: d, nights: meaningNights), streak: TrainingPage.streak(p, day: d), lang)
    }

    /// `window`: the levels of the last nights that have a word, this one included; `streak`: nights in a row under
    /// the range, ending on this one.
    public static func meaning(level: Int, window: [Int], streak: Int, _ lang: Language) -> Meaning? {
        guard level != 0 else { return nil }
        let tr = lang == .tr, below = level < 0
        var lines: [String] = []
        if below {
            let much = level <= -2
            lines.append(tr ? "Gece ölçülerin, vücudunun dün gece alışılmıştan \(much ? "belirgin biçimde" : "biraz") daha çok zorlanmış olabileceğini söylüyor. Sert bir antrenman, kısa ya da geç uyku, alkol, geç yemek ya da stres bunu yapabilir; hangisi olduğunu ölçüler söylemez."
                            : "Last night's measures say your body may have worked \(much ? "clearly" : "a little") harder than it usually does. A hard session, short or late sleep, alcohol, a late meal or stress can do that; the measures can't say which.")
        } else {
            lines.append(tr ? "Gece ölçülerin alışılmış aralığının iyi tarafında: vücudun dün gece alışılmıştan daha rahat çalışmış görünüyor. Dinlenmiş bir geceyle uyumlu; tek gecelik fark yine de küçük bir işaret."
                            : "Last night's measures sit on the good side of your usual range: your body seems to have had an easier night than usual. That fits a rested night; one night's difference is still a small sign.")
        }
        if window.count >= meaningFewest {
            let same = window.filter { below ? $0 <= -1 : $0 >= 1 }.count
            if same <= 1 {
                lines.append(tr ? "Son \(window.count) gecede böyle olan tek gece bu." : "It is the only night like it in your last \(window.count).")
            } else {
                lines.append(tr ? "Son \(window.count) gecenin \(Format.trPossessive(same)) böyleydi." : "\(same) of your last \(window.count) nights were like this.")
            }
        }
        if below {
            switch streak {
            case ...1:
                lines.append(tr ? "Tek gece çoğu zaman bir şey değiştirmez; üst üste birkaç gece sürerse dikkate değer."
                                : "One night rarely changes anything; a few in a row are worth a look.")
            case 2:
                lines.append(tr ? "İki gecedir böyle; bir gece daha sürerse dikkate değer." : "Two nights like this; one more and it is worth a look.")
            default:
                let n = Words.count(streak, lang)
                lines.append(tr ? "\(n.prefix(1).uppercased() + n.dropFirst()) gecedir üst üste böyle. Birkaç gece sürmesi tek geceden daha anlamlı; uykuna ve haftanın yüküne bakmaya değer."
                                : "\(n.prefix(1).uppercased() + n.dropFirst()) nights in a row now. A run of nights means more than one; your sleep and your week's load are worth a look.")
            }
        }
        return Meaning(title: tr ? "Bu ne demek" : "What it means", lines: lines)
    }

    /// The night in a few words: as it is this morning, as it was on an earlier day.
    public static func headline(_ state: Recovery.Status, level: Int?, past: Bool, _ lang: Language) -> String {
        let tr = lang == .tr
        switch state {
        case .noData:
            return tr ? (past ? "O geceden veri yok" : "Dün geceden veri yok") : (past ? "No data from that night" : "No data from last night")
        case .calibrating:
            return tr ? "Aralığın oluşuyor" : "Your range is forming"
        case .partial, .full:
            let l = min(max(level ?? 0, -2), 2)
            if l == 0 { return tr ? (past ? "Alışılmış bir geceydi" : "Her zamanki gibisin") : (past ? "A usual night" : "Just like usual") }
            let far = abs(l) == 2
            if tr {
                // "üstündesin", "üstündeydin"; "altındasın", "altındaydın".
                let place = l > 0 ? "üstünde" : "altında"
                let ending = l > 0 ? (past ? "ydin" : "sin") : (past ? "ydın" : "sın")
                return "Alışılmışın " + (far ? "çok " : "") + place + ending
            }
            let core = (far ? "well " : "") + (l > 0 ? "above" : "below") + " your usual"
            return past ? "You were " + core : core.prefix(1).uppercased() + core.dropFirst()
        }
    }

    static func word(_ side: Int, _ lang: Language) -> String {
        lang == .tr ? ["alışılmışın altında", "alışılmış", "alışılmışın üstünde"][side + 1] : ["below usual", "usual", "above usual"][side + 1]
    }

    /// A row's name, for a widget that carries the row's place but not its words.
    public static func name(_ kind: Measure.Kind, _ lang: Language) -> String {
        switch kind {
        case .hrv: return Words.input(.hrv, lang)
        case .sleepHR: return Words.input(.sleepHR, lang)
        case .resp: return Words.input(.resp, lang)
        case .wtemp: return Words.input(.wtemp, lang)
        case .sleep: return lang == .tr ? "Uyku süresi" : "Sleep"
        case .load: return lang == .tr ? "Yük, son 7 gün" : "Load, last 7 days"
        }
    }

    /// A row's word from the side its value is on: inside the usual range, over it, under it.
    public static func word(_ kind: Measure.Kind, side: Int?, _ lang: Language) -> String {
        guard let side, (-1...1).contains(side) else { return Words.noData(lang) }
        let tr = lang == .tr
        switch kind {
        case .sleep: return (tr ? ["tipiğinden kısa", "tipik", "tipiğinden uzun"] : ["shorter than typical", "typical", "longer than typical"])[side + 1]
        case .load: return (tr ? ["hafif hafta", "alışılmış hafta", "ağır hafta"] : ["light week", "usual week", "heavy week"])[side + 1]
        default: return word(side, lang)
        }
    }

    /// A Recovery input: its usual range is the middle third of the line, as on the chip.
    static func measure(_ c: Today.Chip, _ lang: Language) -> Measure {
        let tr = lang == .tr
        let kind: Measure.Kind
        switch c.input {
        case .hrv: kind = .hrv
        case .sleepHR: kind = .sleepHR
        case .resp: kind = .resp
        case .wtemp: kind = .wtemp
        }
        func bare(_ word: String) -> Measure {
            Measure(kind: kind, name: c.name, value: c.value, unit: c.unit, word: word, side: nil, dot: nil,
                    bandFrom: c.banded ? 1.0 / 3 : nil, bandTo: c.banded ? 2.0 / 3 : nil, low: c.low, high: c.high)
        }
        if c.missing { return bare(tr ? "ölçülmedi" : "not measured") }
        if !c.banded { return bare(tr ? "aralığı oluşuyor" : "range forming") }
        guard let dot = c.dot else { return bare(tr ? "bu gece sayılmadı" : "not counted tonight") }
        let side = dot > 2.0 / 3 ? 1 : (dot < 1.0 / 3 ? -1 : 0)
        return Measure(kind: kind, name: c.name, value: c.value, unit: c.unit, word: word(side, lang), side: side, dot: dot,
                       bandFrom: 1.0 / 3, bandTo: 2.0 / 3, low: c.low, high: c.high)
    }

    /// Last night's sleep against the typical night: the line runs two hours either side of it.
    static func sleep(_ s: Snapshot.SleepCard, _ lang: Language) -> Measure {
        let tr = lang == .tr, name = Self.name(.sleep, lang), unit = tr ? "sa" : "h"
        func bare(_ value: String?, _ word: String) -> Measure {
            Measure(kind: .sleep, name: name, value: value, unit: unit, word: word, side: nil, dot: nil, bandFrom: nil, bandTo: nil,
                    low: nil, high: nil)
        }
        guard let m = s.minutesAsleep else { return bare(nil, tr ? "ana uyku yok" : "no main sleep") }
        guard let t = s.typicalMinutes else { return bare(Format.hoursMinutes(m), tr ? "tipik süren oluşuyor" : "typical night forming") }
        let u = Today.usualSleepMinutes, span = 4 * u
        let side = m > t + u ? 1 : (m < t - u ? -1 : 0)
        return Measure(kind: .sleep, name: name, value: Format.hoursMinutes(m), unit: unit, word: word(.sleep, side: side, lang), side: side,
                       dot: min(max((m - (t - span)) / (2 * span), 0.02), 0.98), bandFrom: 0.375, bandTo: 0.625,
                       low: Format.hoursMinutes(t - u), high: Format.hoursMinutes(t + u))
    }

    /// The trailing week's load against the usual week.
    static func load(_ l: Snapshot.LoadCard, _ lang: Language) -> Measure {
        let tr = lang == .tr, name = Self.name(.load, lang)
        func bare(_ value: String?, _ word: String) -> Measure {
            Measure(kind: .load, name: name, value: value, unit: "", word: word, side: nil, dot: nil, bandFrom: nil, bandTo: nil,
                    low: nil, high: nil)
        }
        guard let w = l.week else { return bare(nil, Words.noData(lang)) }
        guard let lo = l.bandLow, let hi = l.bandHigh, hi > lo else {
            return bare(Format.number(w, lang), tr ? "alışılmış haftan oluşuyor" : "usual week forming")
        }
        let side = w < lo ? -1 : (w > hi ? 1 : 0)
        let margin = 0.6 * (hi - lo), from = lo - margin, width = hi + margin - from
        return Measure(kind: .load, name: name, value: Format.number(w, lang), unit: "", word: word(.load, side: side, lang), side: side,
                       dot: min(max((w - from) / width, 0.02), 0.98), bandFrom: margin / width, bandTo: (hi - from) / width,
                       low: Format.number(lo, lang), high: Format.number(hi, lang))
    }
}
