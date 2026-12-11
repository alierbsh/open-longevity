import Engine
import Foundation

/// The Healthspan (Uzun vade) page as the approved design writes it, with Body Age (the health age; named so by
/// Muhammet, 11 December 2026) as the hero for every age (his decision of 9 December 2026; under 40 with a wider
/// interval and a note): where the habits of the window put the person against someone meeting the guidelines, each
/// input's share and what it was, the direction when it passes its filter, and "What could I change" when every
/// curve agrees.
public struct HealthspanPage: Sendable, Codable {
    /// The health age's name on every screen, in both languages.
    public static let bodyAge = "Body Age"

    /// How Body Age stands against the person's completed years, as the hero says it: "Yaşından biraz genç
    /// duruyorsun" / "You look a little younger than your age". Under a year is "a little"; the same to a tenth is
    /// "your age".
    public static func stand(_ body: Double, age: Int, _ lang: Language) -> String {
        let tr = lang == .tr
        let d = body - Double(age)
        if abs(d) < 0.05 { return tr ? "Yaşınla aynı duruyorsun" : "You look your age" }
        let little = abs(d) < 1
        if tr { return "Yaşından " + (little ? "biraz " : "") + (d < 0 ? "genç" : "büyük") + " duruyorsun" }
        return "You look " + (little ? "a little " : "") + (d < 0 ? "younger" : "older") + " than your age"
    }

    /// The hero's picture: the person's years as arcs around one centre, like growth rings. The last whole year is
    /// the dashed arc; Body Age is the bright one with its range as a band, inside the dashed arc when it is in the
    /// person's favour and outside when it is against them.
    public struct Rings: Sendable, Codable, Equatable {
        public struct Tick: Sendable, Codable, Equatable {
            public let years: Int
            /// The person's own age, written brighter; the others are decades.
            public let own: Bool
        }

        /// Completed years: one arc each.
        public let age: Int
        /// Body Age and its range, in years; nil while there is no number.
        public let body: Double?
        public let low: Double?
        public let high: Double?
        /// Body Age at or under the person's age (also while there is no number).
        public let favorable: Bool
        /// The age at the picture's outer edge.
        public let outer: Double
        /// Ages written under the baseline: the person's own, and the decades that have room beside it.
        public let ticks: [Tick]
        /// "Body Age", "yaşın 30", "her yay bir yıl".
        public let legend: [String]

        /// Recent years get more room than early ones.
        public static let exponent = 1.45
        /// No picture beyond this age: a birth date that cannot be right would ask for thousands of arcs.
        public static let oldest = 130
        /// The least room between two written ages, as a share of the outer radius.
        static let tickGap = 0.105

        static func radius(_ years: Double, outer: Double) -> Double {
            outer > 0 ? Foundation.pow(min(max(years, 0) / outer, 1), exponent) : 0
        }

        /// An age's distance from the centre, as a share of the outer radius.
        public func radius(_ years: Double) -> Double { Self.radius(years, outer: outer) }

        public init(age: Int, body: Double? = nil, low: Double? = nil, high: Double? = nil, _ lang: Language) {
            let tr = lang == .tr
            self.age = age
            self.body = body
            // A range always holds its estimate.
            self.low = body.map { min(low ?? $0, $0) }
            self.high = body.map { max(high ?? $0, $0) }
            favorable = (body ?? Double(age)) <= Double(age)
            // A little beyond the furthest thing drawn, so its glow has room.
            let furthest = max(Double(age), self.high ?? 0)
            let outer = furthest * 1.02 + 0.4
            self.outer = outer
            var ticks = [Tick(years: age, own: true)]
            var last = Self.radius(Double(age), outer: outer)
            for decade in stride(from: (age / 10) * 10, to: 0, by: -10) where decade != age {
                let r = Self.radius(Double(decade), outer: outer)
                if r < 0.06 { break }
                if last - r >= Self.tickGap {
                    ticks.append(Tick(years: decade, own: false))
                    last = r
                } else if ticks.count > 1 {
                    // The decades have run out of room; nearer the centre they only get closer.
                    break
                }
                // Otherwise it is only too close to the person's own age: that one is left out.
            }
            self.ticks = ticks
            legend = [HealthspanPage.bodyAge, tr ? "yaşın \(age)" : "age \(age)", tr ? "her yay bir yıl" : "each arc is a year"]
        }
    }

    public struct Contribution: Sendable, Codable, Equatable {
        public let input: Healthspan.Input
        public let name: String
        /// Years in the person's favour (negative: against them), to one decimal; nil when missing.
        public let years: Double?
        /// "0,6 lehine", "0,3 aleyhine", "0", or "veri yok".
        public let text: String
        /// What the input was in the window ("avg 10,500 steps a day").
        public let definition: String?
    }

    /// Where the hero's band and dot sit, in years in the person's favour (negative: against), before clipping
    /// to the axis.
    public struct Position: Sendable, Codable, Equatable {
        public let estimate: Double
        public let low: Double
        public let high: Double
    }

    /// One "What could I change" card: "≈0,3" · "yıl lehine" · "Yatış saatini sabitle" · "haftalık oynama 65 → 35 dk".
    public struct ChangeCard: Sendable, Codable, Equatable {
        public let change: Healthspan.Change
        public let value: String
        public let label: String
        public let title: String
        public let detail: String
    }

    public let state: Healthspan.State
    public let title: String
    /// "Last 180 days · vs. someone meeting the guidelines".
    public let heading: String
    /// The whole reading in one sentence, for VoiceOver and sharing.
    public let sentence: String
    /// The hero: Body Age ("20,8") with its label and range.
    public let value: String?
    public let label: String?
    public let range: String?
    /// Age and the difference from someone meeting the guidelines ("yaşın 22 · 1,2 yıl lehine").
    public let difference: String?
    /// Under 40 only: the estimate is extrapolated.
    public let ageNote: String?
    public let position: Position?
    /// The hero's picture; without a Body Age while there is no number, nil only for an age under a year or one
    /// nobody has.
    public var rings: Rings? = nil
    /// Ends of the hero's axis ("4 yıl lehine", "4 yıl aleyhine"); zero sits in the middle.
    public let axisFavor: String
    public let axisAgainst: String
    /// State of the estimate: complete, early, missing inputs, how much history it rests on.
    public let status: String
    public let contributionsTitle: String
    /// Most in the person's favour first, missing inputs last.
    public let contributions: [Contribution]
    /// Years from the zero line to either end of the contributions' bars: 1, or more when one contribution is
    /// bigger (up to the next half year). Every row is drawn on it, so the lengths compare.
    public var contributionSpan: Double? = nil
    /// The ends of that axis: "1 yıl lehine", "1 yıl aleyhine".
    public var contributionAxisFavor: String? = nil
    public var contributionAxisAgainst: String? = nil
    public let directionTitle: String
    /// "Moving in your favor", with "last 4 weeks · mostly regularity" beside it.
    public let direction: String?
    /// Whether the direction runs in the person's favor (for its color); nil without a direction.
    public let directionFavorable: Bool?

    /// The estimate week by week over the last six months, in years in favor, with its range.
    public struct TrendPoint: Sendable, Codable, Equatable {
        public let daysAgo: Int
        public let favor: Double
        public let low: Double
        public let high: Double
    }

    /// Oldest first; set by the board (it needs the whole pipeline).
    public var trend: [TrendPoint]? = nil
    /// Month names under the chart: its first week, its middle, this week.
    public var trendLabels: [String]? = nil
    /// Each week under the finger: "3 Ara · 1,2 yıl lehine (0,4 – 2,0)".
    public var trendTips: [String]? = nil
    /// The six months in a sentence, for VoiceOver.
    public var trendSummary: String? = nil
    public let directionDetail: String?
    public let changesTitle: String
    public let changes: [ChangeCard]
    /// Instead of the cards when there is a number but no change passes.
    public let noChange: String?
    /// Under the changes.
    public let footnote: String

    /// The design's order, used between equal contributions.
    static let order: [Healthspan.Input] = [.steps, .vo2, .activity, .rhr, .sleep, .strength, .regularity]
    static let axisYears = 4

    public init(_ r: Healthspan.Reading, age: Double, female: Bool, _ lang: Language) {
        let tr = lang == .tr
        let a = r.assessment
        state = a.state
        let inputsCount = Healthspan.Input.allCases.count, present = inputsCount - a.missing.count
        let days = min(r.historyDays, Healthspan.windowDays)
        title = tr ? "Uzun vade" : "Healthspan"
        heading = tr ? "Son \(r.windowDays ?? Healthspan.windowDays) gün · önerilere uyan birine göre"
                     : "Last \(r.windowDays ?? Healthspan.windowDays) days · vs. someone meeting the guidelines"
        axisFavor = tr ? "\(Self.axisYears) yıl lehine" : "\(Self.axisYears) yrs in favor"
        axisAgainst = tr ? "\(Self.axisYears) yıl aleyhine" : "\(Self.axisYears) yrs against"
        contributionsTitle = tr ? "Katkılar" : "Contributions"
        directionTitle = tr ? "Gidişat · 6 ay" : "Direction · 6 months"
        changesTitle = tr ? "Neyi değiştirsem" : "What could I change"
        footnote = tr ? "Yalnızca birden çok çalışmanın aynı yönü gösterdiği girdiler. Gözlemsel tahmin; bir söz değil."
                      : "Only inputs where several studies point the same way. An observational estimate, not a promise."
        let all = Self.order.enumerated().map { ($0.offset, Self.contribution($0.element, a, r.inputs, age: age, female: female, lang)) }
        contributions = all.sorted { x, y in
            switch (x.1.years, y.1.years) {
            case let (p?, q?) where p != q: return p > q
            case (.some, nil): return true
            case (nil, .some): return false
            default: return x.0 < y.0
            }
        }.map(\.1)
        let largest = contributions.compactMap { $0.years.map(abs) }.max() ?? 0
        let span = max(1, (largest / 0.5).rounded(.up) * 0.5)
        let spanText = Format.number(span, decimals: span == span.rounded() ? 0 : 1, lang)
        let unit = span == 1 ? "yr" : "yrs"
        contributionSpan = span
        contributionAxisFavor = tr ? "\(spanText) yıl lehine" : "\(spanText) \(unit) in favor"
        contributionAxisAgainst = tr ? "\(spanText) yıl aleyhine" : "\(spanText) \(unit) against"
        changes = r.suggestions.map { Self.card($0, lang) }
        direction = r.direction.map { d in
            d.trend == .better ? (tr ? "Lehine kayıyor" : "Moving in your favor") : (tr ? "Aleyhine kayıyor" : "Moving against you")
        }
        directionFavorable = r.direction.map { $0.trend == .better }
        directionDetail = r.direction?.input.map { i in
            tr ? "son 4 hafta · en çok \(Self.lower(i, lang))" : "last 4 weeks · mostly \(Self.lower(i, lang))"
        }
        // Completed years, so the hero adds up with the age the person knows.
        let years = Int(age.rounded(.down))
        // An arc a year: only for an age a person can have.
        let drawn = (1...Rings.oldest).contains(years)
        if drawn { rings = Rings(age: years, lang) }
        switch a.state {
        case .calibrating:
            let n = min(r.historyDays, 30)
            sentence = tr ? "İlk tahmin için 30 gün gerekiyor; şimdilik 30 günün \(Format.trPossessive(n))."
                          : "A first estimate needs 30 days; \(n) of 30 so far."
            value = nil; label = nil; range = nil; difference = nil; ageNote = nil; position = nil; noChange = nil
            status = tr ? "Kalibre oluyor · 30 günün \(Format.trPossessive(n))" : "Calibrating · \(n) of 30 days"
            return
        case .noNumber:
            sentence = tr ? "Bir sayı için en az \(Healthspan.minInputs) girdi gerekiyor; şu an \(present)."
                          : "A number needs at least \(Healthspan.minInputs) inputs; there are \(present) now."
            value = nil; label = nil; range = nil; difference = nil; ageNote = nil; position = nil; noChange = nil
            status = tr ? "Sayı yok · 7 girdinin \(Format.trPossessive(present))" : "No number · \(present) of 7 inputs"
            return
        case .partial, .early, .full:
            break
        }
        noChange = changes.isEmpty ? (tr ? "Şimdilik öne çıkan bir değişiklik yok." : "Nothing stands out to change right now.") : nil
        let favor = -(a.value ?? 0)
        let shown = Format.number(abs(favor), decimals: 1, lang)
        let even = shown == Format.number(0, decimals: 1, lang)
        let window = r.windowDays ?? days
        let h = Healthspan.healthAge(a, age: Double(years))!
        if drawn { rings = Rings(age: years, body: h.value, low: h.low, high: h.high, lang) }
        let healthAge = Format.number(h.value, decimals: 1, lang)
        let lo = Format.number(h.low, decimals: 1, lang), hi = Format.number(h.high, decimals: 1, lang)
        let diff: String
        if even {
            diff = tr ? "fark yok" : "no difference"
        } else if favor > 0 {
            diff = tr ? "\(shown) yıl lehine" : "\(shown) years in your favor"
        } else {
            diff = tr ? "\(shown) yıl aleyhine" : "\(shown) years against you"
        }
        sentence = tr ? "Son \(window) gün, \(Self.bodyAge)’in yaklaşık \(healthAge) (aralık \(lo) – \(hi)); önerilere uyan birine göre \(diff)."
                      : "Over the last \(window) days, your \(Self.bodyAge) is about \(healthAge) (range \(lo) – \(hi)), \(diff) compared with someone meeting the guidelines."
        value = healthAge
        label = Self.bodyAge
        range = tr ? "aralık \(lo) – \(hi)" : "range \(lo) – \(hi)"
        difference = tr ? "yaşın \(years) · \(diff)" : "age \(years) · \(diff)"
        ageNote = h.extrapolated ? (tr ? "40 yaşın altında bu tahmin daha belirsiz." : "Under 40, this estimate is less certain.") : nil
        position = Position(estimate: favor, low: Double(years) - h.high, high: Double(years) - h.low)
        var kind: [String] = []
        if a.early { kind.append(tr ? "Erken tahmin" : "Early estimate") }
        if !a.missing.isEmpty { kind.append(tr ? (kind.isEmpty ? "Eksik girdi" : "eksik girdi") : (kind.isEmpty ? "Missing inputs" : "missing inputs")) }
        if kind.isEmpty { kind.append(tr ? "Tam" : "Complete") }
        var line = kind.joined(separator: " · ")
        line += tr ? " · \(Healthspan.windowDays) günün \(Format.trPossessive(days)) · \(inputsCount) girdinin \(Format.trPossessive(present)) · haftalık güncellenir"
                   : " · \(days) of \(Healthspan.windowDays) days · \(present) of \(inputsCount) inputs · updated weekly"
        status = line
    }

    static func name(_ i: Healthspan.Input, _ lang: Language) -> String {
        let tr = lang == .tr
        switch i {
        case .steps: return tr ? "Adım" : "Steps"
        case .activity: return tr ? "Aktivite" : "Activity"
        case .strength: return tr ? "Kuvvet" : "Strength"
        case .sleep: return tr ? "Uyku süresi" : "Sleep duration"
        case .regularity: return tr ? "Düzen" : "Regularity"
        case .rhr: return tr ? "Dinlenme nabzı" : "Resting HR"
        case .vo2: return "VO₂ max"
        }
    }

    /// The input inside a sentence ("mostly regularity").
    static func lower(_ i: Healthspan.Input, _ lang: Language) -> String {
        let tr = lang == .tr
        switch i {
        case .steps: return tr ? "adım" : "steps"
        case .activity: return tr ? "aktivite" : "activity"
        case .strength: return tr ? "kuvvet" : "strength"
        case .sleep: return tr ? "uyku" : "sleep"
        case .regularity: return tr ? "düzen" : "regularity"
        case .rhr: return tr ? "dinlenme nabzı" : "resting heart rate"
        case .vo2: return "VO₂ max"
        }
    }

    static func rounded(_ x: Double, to step: Double) -> Double { (x / step).rounded(.toNearestOrAwayFromZero) * step }

    static func contribution(_ i: Healthspan.Input, _ a: Healthspan.Assessment, _ x: Healthspan.Inputs?, age: Double, female: Bool,
                             _ lang: Language) -> Contribution {
        let tr = lang == .tr
        guard let c = a.contributions[i] else {
            return Contribution(input: i, name: name(i, lang), years: nil, text: tr ? "veri yok" : "no data", definition: nil)
        }
        let favor = -c
        let n = Format.number(abs(favor), decimals: 1, lang)
        let text: String
        if n == Format.number(0, decimals: 1, lang) {
            text = "0"
        } else {
            text = tr ? "\(n) \(favor > 0 ? "lehine" : "aleyhine")" : "\(n) \(favor > 0 ? "in favor" : "against")"
        }
        var definition: String?
        if let x {
            switch i {
            case .steps:
                definition = x.steps.map { s in
                    let v = Format.number(rounded(s, to: 100), lang)
                    return tr ? "günde ort. \(v) adım" : "avg \(v) steps a day"
                }
            case .activity:
                if let m = x.mpa, let v = x.vpa {
                    let mm = Format.number(rounded(m, to: 5), lang), vv = Format.number(rounded(v, to: 5), lang)
                    definition = tr ? "antrenmanda haftada \(mm) dk orta, \(vv) dk yüksek" : "\(mm) min moderate, \(vv) min vigorous a week in workouts"
                }
            case .strength:
                definition = x.strength.map { s in
                    let v = Format.number(rounded(s, to: 5), lang)
                    return tr ? "haftada \(v) dk; 40 dakikada doyuyor" : "\(v) min a week; benefit plateaus at 40"
                }
            case .sleep:
                definition = x.sleepHours.map { h in
                    Format.duration(minutes: h * 60, lang) + (tr ? "; 7 saatin üstünde ek kazanç yok" : "; no extra gain above 7 hours")
                }
            case .regularity:
                definition = x.onsetSD.map { sd in
                    let v = Format.number(rounded(sd, to: 5), lang)
                    return tr ? "dalış saatin haftada \(v) dk oynuyor" : "your sleep onset swings \(v) min a week"
                }
            case .rhr:
                definition = x.rhr.map { tr ? "gündüz değeri \(Format.number($0, lang)) atım/dk" : "daytime value \(Format.number($0, lang)) bpm" }
            case .vo2:
                definition = x.vo2.map { v in
                    let e = Format.number(Healthspan.expectedVO2(age: age, female: female, kg: x.kg), lang)
                    return tr ? "\(Format.number(v, lang)); yaşına ve kilona göre beklenen \(e)"
                              : "\(Format.number(v, lang)); \(e) expected for your age and weight"
                }
            }
        }
        return Contribution(input: i, name: name(i, lang), years: rounded(favor, to: 0.1), text: text, definition: definition)
    }

    /// Under a year to the nearest 0,05 ("0,25", "0,3"), from a year on to one decimal.
    static func approx(_ years: Double, _ lang: Language) -> String {
        let r = years < 1 ? rounded(years, to: 0.05) : rounded(years, to: 0.1)
        let hundredths = Int((r * 100).rounded()) % 10 != 0
        return "≈" + Format.number(r, decimals: hundredths ? 2 : 1, lang)
    }

    static func card(_ s: Healthspan.Suggestion, _ lang: Language) -> ChangeCard {
        let tr = lang == .tr
        func five(_ x: Double) -> String { Format.number(rounded(x, to: 5), lang) }
        let title: String, detail: String
        switch s.change {
        case .regularity:
            title = tr ? "Yatış saatini sabitle" : "Keep a steady bedtime"
            detail = tr ? "haftalık oynama \(five(s.from)) → \(five(s.to)) dk" : "weekly swing \(five(s.from)) → \(five(s.to)) min"
        case .vigorous:
            title = tr ? "Haftada +30 dk yüksek yoğunluk" : "+30 min vigorous a week"
            detail = tr ? "antrenman içinde" : "within workouts"
        case .steps:
            let a = Format.number(rounded(s.from, to: 100), lang), b = Format.number(rounded(s.to, to: 100), lang)
            title = tr ? "Günde +\(Format.number(1000, lang)) adım" : "+\(Format.number(1000, lang)) steps a day"
            detail = tr ? "günlük ortalama \(a) → \(b)" : "daily average \(a) → \(b)"
        case .strength:
            title = tr ? "Haftada +30 dk kuvvet" : "+30 min strength a week"
            detail = tr ? "haftada \(five(s.from)) → \(five(s.to)) dk" : "\(five(s.from)) → \(five(s.to)) min a week"
        case .sleep:
            title = tr ? "Her gece +30 dk uyku" : "+30 min sleep a night"
            detail = "\(Format.duration(minutes: s.from * 60, lang)) → \(Format.duration(minutes: s.to * 60, lang))"
        }
        return ChangeCard(change: s.change, value: approx(s.years, lang), label: tr ? "yıl lehine" : "years in your favor",
                          title: title, detail: detail)
    }
}

extension HealthspanPage {
    /// Weeks shown in the direction chart.
    public static let trendWeeks = 26

    /// The direction chart from the pipeline: one reading a week ending `day` (`todayStart`: its midnight).
    public mutating func addTrend(_ p: Pipeline, day: Int, todayStart: Int, _ lang: Language) {
        let points = stride(from: Self.trendWeeks - 1, through: 0, by: -1).compactMap { k -> TrendPoint? in
            let d = day - 7 * k
            guard d >= 0 else { return nil }
            let a = p.healthspan(on: d, direction: false).assessment
            guard let v = a.value, let lo = a.low, let hi = a.high else { return nil }
            return TrendPoint(daysAgo: 7 * k, favor: -v, low: -hi, high: -lo)
        }
        trend = points
        let tr = lang == .tr
        func years(_ x: Double) -> String {
            let v = Format.number(abs(x), decimals: 1, lang)
            if x > 0 { return tr ? "\(v) yıl lehine" : "\(v) years in your favor" }
            if x < 0 { return tr ? "\(v) yıl aleyhine" : "\(v) years against you" }
            return "0"
        }
        trendTips = points.map { pt in
            Format.dayMonth(todayStart - pt.daysAgo * 86_400, lang) + " · " + years(pt.favor) + " ("
                + Format.number(pt.low, decimals: 1, signed: true, lang) + " – " + Format.number(pt.high, decimals: 1, signed: true, lang) + ")"
        }
        if let a = points.first, let b = points.last {
            trendSummary = tr ? "\(points.count) hafta. İlk hafta \(years(a.favor)), bu hafta \(years(b.favor))."
                              : "\(points.count) weeks. First week \(years(a.favor)), this week \(years(b.favor))."
        }
        if let first = points.first {
            let month = { (ago: Int) in Format.monthsShort[lang]![Format.Day(todayStart - ago * 86_400).month - 1] }
            trendLabels = [month(first.daysAgo), month(first.daysAgo / 2), month(0)]
        }
    }
}
