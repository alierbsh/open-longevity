import Engine

/// The Healthspan (Uzun vade) page: where the habits of the window put the person against someone
/// meeting the guidelines, in years in their favour or against them, with the range, the state of the
/// estimate, each input's share and, when it passes its filter, the direction.
public struct HealthspanPage: Sendable, Codable {
    public struct Contribution: Sendable, Codable, Equatable {
        public let input: Healthspan.Input
        public let name: String
        /// Years in the person's favour (negative: against them); nil when the input is missing.
        public let years: Double?
        public let text: String
        /// What the input was in the window ("avg 10,500 steps a day").
        public let definition: String?
    }

    public let state: Healthspan.State
    public let title: String
    /// "Last 180 days · vs. someone meeting the guidelines".
    public let heading: String
    /// The whole reading in one sentence, for VoiceOver and sharing.
    public let sentence: String
    /// The hero number, years in favour or against ("0,8").
    public let value: String?
    public let label: String?
    public let range: String?
    /// State of the estimate: complete, early, missing inputs, how much history it rests on.
    public let status: String
    public let contributionsTitle: String
    public let contributions: [Contribution]
    /// "Moving in your favor", with "last 4 weeks · mostly regularity" under it.
    public let direction: String?
    public let directionDetail: String?
    public let footnote: String

    static let order: [Healthspan.Input] = [.steps, .activity, .strength, .sleep, .regularity, .rhr, .vo2]

    public init(_ r: Healthspan.Reading, age: Double, female: Bool, _ lang: Language) {
        let tr = lang == .tr
        let a = r.assessment
        state = a.state
        let inputsCount = Healthspan.Input.allCases.count, present = inputsCount - a.missing.count
        let days = min(r.historyDays, Healthspan.windowDays)
        title = tr ? "Uzun vade" : "Healthspan"
        heading = tr ? "Son \(r.windowDays ?? Healthspan.windowDays) gün · önerilere uyan birine göre"
                     : "Last \(r.windowDays ?? Healthspan.windowDays) days · vs. someone meeting the guidelines"
        contributionsTitle = tr ? "Katkılar" : "Contributions"
        footnote = tr ? "Yalnızca birden çok çalışmanın aynı yönü gösterdiği girdiler. Gözlemsel tahmin; bir söz değil."
                      : "Only inputs where several studies point the same way. An observational estimate, not a promise."
        contributions = Self.order.map { Self.contribution($0, a, r.inputs, age: age, female: female, lang) }
        direction = r.direction.map { d in
            d.trend == .better ? (tr ? "Lehine kayıyor" : "Moving in your favor") : (tr ? "Aleyhine kayıyor" : "Moving against you")
        }
        directionDetail = r.direction?.input.map { i in
            tr ? "son 4 hafta · en çok \(Self.lower(i, lang))" : "last 4 weeks · mostly \(Self.lower(i, lang))"
        }
        switch a.state {
        case .calibrating:
            let n = min(r.historyDays, 30)
            sentence = tr ? "İlk tahmin için 30 gün gerekiyor; şimdilik 30 günün \(Format.trPossessive(n))."
                          : "A first estimate needs 30 days; \(n) of 30 so far."
            value = nil; label = nil; range = nil
            status = tr ? "Kalibre oluyor · 30 günün \(Format.trPossessive(n))" : "Calibrating · \(n) of 30 days"
            return
        case .noNumber:
            sentence = tr ? "Bir sayı için en az \(Healthspan.minInputs) girdi gerekiyor; şu an \(present)."
                          : "A number needs at least \(Healthspan.minInputs) inputs; there are \(present) now."
            value = nil; label = nil; range = nil
            status = tr ? "Sayı yok · 7 girdinin \(Format.trPossessive(present))" : "No number · \(present) of 7 inputs"
            return
        case .partial, .early, .full:
            break
        }
        let favor = -(a.value ?? 0)
        let shown = Format.number(abs(favor), decimals: 1, lang)
        let even = shown == Format.number(0, decimals: 1, lang)
        var lo = -(a.high ?? 0), hi = -(a.low ?? 0)
        if lo > hi { swap(&lo, &hi) }
        let interval = "\(Format.number(lo, decimals: 1, lang)) – \(Format.number(hi, decimals: 1, lang))"
        let window = r.windowDays ?? days
        if even {
            sentence = tr ? "Son \(window) gün, önerilere uyan biriyle yaklaşık aynı yerde (aralık \(interval))."
                          : "Over the last \(window) days, about level with someone meeting the guidelines (range \(interval))."
            label = tr ? "yıl" : "years"
        } else if favor > 0 {
            sentence = tr ? "Son \(window) gün, önerilere uyan birine göre yaklaşık \(shown) yıl lehine (aralık \(interval))."
                          : "Over the last \(window) days, about \(shown) years in your favor compared with someone meeting the guidelines (range \(interval))."
            label = tr ? "yıl lehine" : "years in your favor"
        } else {
            sentence = tr ? "Son \(window) gün, önerilere uyan birine göre yaklaşık \(shown) yıl aleyhine (aralık \(interval))."
                          : "Over the last \(window) days, about \(shown) years against you compared with someone meeting the guidelines (range \(interval))."
            label = tr ? "yıl aleyhine" : "years against you"
        }
        value = shown
        range = tr ? "aralık \(Format.number(lo, decimals: 1, lang)) – \(Format.number(hi, decimals: 1, lang)) yıl"
                   : "range \(Format.number(lo, decimals: 1, lang)) – \(Format.number(hi, decimals: 1, lang)) years"
        var kind: [String] = []
        if a.early { kind.append(tr ? "Erken tahmin" : "Early estimate") }
        if !a.missing.isEmpty { kind.append(tr ? (kind.isEmpty ? "Eksik girdi" : "eksik girdi") : (kind.isEmpty ? "Missing inputs" : "missing inputs")) }
        if kind.isEmpty { kind.append(tr ? "Tam" : "Complete") }
        var line = kind.joined(separator: " · ")
        line += tr ? " · \(Healthspan.windowDays) günün \(Format.trPossessive(days)) · \(inputsCount) girdinin \(Format.trPossessive(present)) · haftalık güncellenir"
                   : " · \(days) of \(Healthspan.windowDays) days · \(present) of \(inputsCount) inputs · updated weekly"
        if r.ageExtrapolated {
            line += tr ? ". 40 yaşın altında “sağlık yaşı” yerine bu karşılaştırma gösterilir."
                       : ". Under 40, this comparison is shown instead of a “health age”."
        }
        status = line
    }

    static func name(_ i: Healthspan.Input, _ lang: Language) -> String {
        let tr = lang == .tr
        switch i {
        case .steps: return tr ? "Adım" : "Steps"
        case .activity: return tr ? "Aktivite" : "Activity"
        case .strength: return tr ? "Kuvvet" : "Strength"
        case .sleep: return tr ? "Uyku" : "Sleep"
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
            text = tr ? "\(n) yıl" : "\(n) yrs"
        } else {
            text = tr ? "\(n) yıl \(favor > 0 ? "lehine" : "aleyhine")" : "\(n) yrs \(favor > 0 ? "in favor" : "against")"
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
                definition = x.rhr.map { tr ? "dinlenme \(Format.number($0, lang)) atım/dk" : "resting \(Format.number($0, lang)) bpm" }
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
}
