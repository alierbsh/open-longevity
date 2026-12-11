import Foundation
import Engine

/// The design's Trends screen (B_Trends) above "seen together": one metric at a time over a period, nightly
/// values with their 7-day average and the usual band; what changed in the last four weeks; and each habit's
/// association as a bar between "worse" and "better".
extension TrendsPage {
    public enum MetricKind: String, CaseIterable, Sendable, Codable {
        case hrv, recovery, sleepHR, sleepDuration, regularity, load, restingHR, vo2max
    }

    /// One day of a metric: its value, the 7-day average, the usual band.
    public struct Point: Sendable, Codable, Equatable {
        public let value: Double?
        public let mean: Double?
        public let low: Double?
        public let high: Double?
    }

    public struct Metric: Sendable, Codable {
        public let kind: MetricKind
        public let name: String
        /// "HRV · 7 günlük ortalama".
        public let caption: String
        public let unit: String
        /// Up to a year of days, oldest first, today last.
        public let days: [Point]
    }

    public struct Period: Sendable, Codable, Equatable {
        public let label: String
        public let days: Int
    }

    public struct Change: Sendable, Codable, Equatable {
        public let title: String
        public let detail: String
        /// The drift runs the good way (green) or the bad way (orange).
        public let favorable: Bool
    }

    /// A habit's strongest association: where it falls between worse and better, with its noise band.
    public struct EffectRow: Sendable, Codable, Equatable {
        public let title: String
        public let detail: String
        /// Estimate and band on a −1…1 scale (spreads; sleep in hours), better to the right.
        public let estimate: Double
        public let low: Double
        public let high: Double
        public let clear: Bool
    }

    public static let periodDays = [30, 90, 180, 365]

    static func periods(_ lang: Language) -> [Period] {
        let labels = lang == .tr ? ["1A", "3A", "6A", "1Y"] : ["1M", "3M", "6M", "1Y"]
        return zip(labels, periodDays).map { Period(label: $0, days: $1) }
    }

    static func name(_ k: MetricKind, _ lang: Language) -> String {
        let tr = lang == .tr
        switch k {
        case .hrv: return "HRV"
        case .recovery: return tr ? "Toparlanma" : "Recovery"
        case .sleepHR: return tr ? "Uyku nabzı" : "Sleep HR"
        case .sleepDuration: return tr ? "Uyku süresi" : "Sleep duration"
        case .regularity: return tr ? "Düzen" : "Regularity"
        case .load: return tr ? "Yük" : "Load"
        case .restingHR: return tr ? "Dinlenme" : "Resting HR"
        case .vo2max: return "VO₂ max"
        }
    }

    static func unit(_ k: MetricKind, _ lang: Language) -> String {
        let tr = lang == .tr
        switch k {
        case .hrv: return "ms"
        case .sleepHR, .restingHR: return tr ? "atım/dk" : "bpm"
        case .vo2max: return tr ? "ml/kg/dk" : "ml/kg/min"
        default: return ""
        }
    }

    /// Each metric over the last year ending `day`.
    static func metrics(_ p: Pipeline, day d: Int, _ lang: Language) -> [Metric] {
        let tr = lang == .tr
        let first = max(0, d - 364)
        let range = Array(first...d)
        let nt = p.nightTable
        func points(_ value: (Int) -> Double?, band: (Int) -> (Double, Double)?) -> [Point] {
            let values = range.map(value)
            return values.indices.map { i in
                let window = values[max(0, i - 6)...i].compactMap { $0 }
                let b = band(range[i])
                return Point(value: values[i], mean: window.count >= 3 ? window.reduce(0, +) / Double(window.count) : nil,
                             low: b?.0, high: b?.1)
            }
        }
        func usual(_ i: Recovery.Input, _ f: @escaping (Double) -> Double = { $0 }) -> (Int) -> (Double, Double)? {
            { d in p.recovery[d].usual[i].map { (f($0.lowerBound), f($0.upperBound)) } }
        }
        return MetricKind.allCases.map { k in
            let days: [Point]
            switch k {
            case .hrv: days = points({ nt[$0]?.lnNorm.map(Foundation.exp) }, band: usual(.hrv, Foundation.exp))
            case .recovery: days = points({ p.recovery[$0].composite }, band: { p.recovery[$0].composite == nil ? nil : (-1, 1) })
            case .sleepHR: days = points({ nt[$0]?.hrTrim }, band: usual(.sleepHR))
            case .sleepDuration:
                days = points({ p.nights.main[$0]?.tst }, band: { d in
                    p.sleep[d].typical.map { ($0 - Today.usualSleepMinutes, $0 + Today.usualSleepMinutes) }
                })
            case .regularity: days = points({ p.sleep[$0].sri14 }, band: { _ in nil })
            case .load:
                days = points({ p.daytime.load[$0].week }, band: { d in
                    let l = p.daytime.load[d]
                    guard let lo = l.bandLow, let hi = l.bandHigh else { return nil }
                    return (lo, hi)
                })
            case .restingHR:
                days = points({ p.daytime.dayRHR[$0] }, band: { d in
                    d + 1 < p.monitor.count ? p.monitor[d + 1].range[.dayRHR].map { ($0.lowerBound, $0.upperBound) } : nil
                })
            case .vo2max: days = points({ p.healthspanDaily[$0].vo2 }, band: { _ in nil })
            }
            let name = Self.name(k, lang)
            let caption = k == .vo2max ? name : name + (tr ? " · 7 günlük ortalama" : " · 7-day average")
            return Metric(kind: k, name: name, caption: caption, unit: Self.unit(k, lang), days: days)
        }
    }

    /// The drifting vitals of the last four weeks against the 90 days before.
    static func changes(_ m: Snapshot.MonitorCard, _ lang: Language) -> [Change] {
        let tr = lang == .tr
        return m.changing.map { v in
            let d = m.drift[v] ?? 0
            let up = d > 0
            let size = Format.number(abs(d), decimals: 1, lang)
            var detail = tr ? "Son 28 gece, önceki 90 geceden \(size) yayılım \(up ? "yüksek" : "düşük")."
                            : "The last 28 nights are \(size) spreads \(up ? "higher" : "lower") than the 90 before."
            if !m.outside.contains(v) {
                detail = String(detail.dropLast()) + (tr ? "; alışılmış aralık içinde." : "; within the usual range.")
            }
            let name = Words.vital(v, lang)
            let title = name.prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + name.dropFirst()
                + (tr ? (up ? " yukarı kayıyor" : " aşağı kayıyor") : (up ? " drifting up" : " drifting down"))
            return Change(title: title, detail: detail, favorable: d * v.bad < 0)
        }
    }

    /// Minutes of sleep that span the whole axis.
    static let sleepScaleMinutes = 60.0

    static func effects(_ results: [Effects.Result], _ lang: Language) -> [EffectRow] {
        let tr = lang == .tr
        return Effects.Habit.allCases.compactMap { h in
            let rows = results.filter { $0.habit == h && $0.adjusted != nil }
            let shown = rows.filter(\.shown)
            let ready = rows.filter { $0.moreYes == 0 && $0.moreNo == 0 }
            guard let r = shown.max(by: { abs(Self.scaled($0)) < abs(Self.scaled($1)) })
                ?? ready.min(by: { ($0.p ?? 2) < ($1.p ?? 2) })
                ?? rows.max(by: { $0.yes < $1.yes }) else { return nil }
            let b = Self.scaled(r)
            let noise = (r.noise ?? 0) / (r.outcome == .sleepMinutes ? sleepScaleMinutes : 1)
            func clip(_ x: Double) -> Double { min(max(x, -1), 1) }
            let outcome: String
            switch r.outcome {
            case .recovery: outcome = tr ? "toparlanma" : "recovery"
            case .sleepHR: outcome = tr ? "gece nabzı" : "sleeping heart rate"
            case .hrv: outcome = "HRV"
            case .sleepMinutes: outcome = tr ? "uyku süresi" : "sleep duration"
            }
            return EffectRow(title: lead(h, lang), detail: outcome + (tr ? " · \(r.yes) gece" : " · \(r.yes) nights"),
                             estimate: clip(b), low: clip(b - noise), high: clip(b + noise), clear: r.shown)
        }
    }

    /// The coefficient on the axis: spreads, better to the right (the engine already turns sleeping heart rate
    /// round); sleep in hours.
    static func scaled(_ r: Effects.Result) -> Double {
        let b = r.adjusted ?? 0
        return r.outcome == .sleepMinutes ? b / sleepScaleMinutes : b
    }
}

extension TrendsPage.Metric {
    /// The last 7-day average in the period and its change since the period began: "64" and "+6 ms · 90 gün".
    public func summary(days n: Int, _ lang: Language) -> (value: String?, change: String?) {
        let tail = Array(days.suffix(n))
        guard let last = tail.last(where: { $0.mean != nil })?.mean else {
            return (tail.last(where: { $0.value != nil })?.value.map { format($0, lang) }, nil)
        }
        let value: String = kind == .recovery ? Words.level(Int(last.rounded()), lang) : format(last, lang)
        guard kind != .recovery, let start = tail.first(where: { $0.mean != nil })?.mean, tail.count >= 14 else { return (value, nil) }
        let diff = last - start
        let shown = kind == .sleepDuration ? Format.number(diff, signed: true, lang) + (lang == .tr ? " dk" : " min")
                                           : formatSigned(diff, lang) + (unit.isEmpty ? "" : " " + unit)
        return (value, shown + " · " + (lang == .tr ? "\(n) gün" : "\(n) days"))
    }

    /// The period in a few words: "Üç ayda yavaş yavaş yükseldi". The change is measured against the usual range:
    /// under a quarter of its width nothing changed, under its whole width slowly, beyond that clearly.
    public func headline(days n: Int, _ lang: Language) -> String {
        let tr = lang == .tr
        let tail = Array(days.suffix(n))
        let means = tail.compactMap(\.mean)
        guard let last = means.last, let first = means.first, means.count >= 14 else {
            return tr ? "Henüz bir eğilim yok" : "No trend yet"
        }
        if kind == .recovery { return Words.level(Int(last.rounded()), lang) }
        let period: String
        switch n {
        case ...45: period = tr ? "Bir ayda" : "Over a month,"
        case ...120: period = tr ? "Üç ayda" : "Over three months,"
        case ...270: period = tr ? "Altı ayda" : "Over six months,"
        default: period = tr ? "Bir yılda" : "Over a year,"
        }
        let width = tail.last(where: { $0.low != nil && $0.high != nil }).map { $0.high! - $0.low! } ?? abs(last) * 0.2
        let change = last - first
        if abs(change) < 0.25 * width { return period + (tr ? " pek değişmedi" : " barely changed") }
        let clear = abs(change) >= width
        if tr { return period + (clear ? " belirgin biçimde " : " yavaş yavaş ") + (change > 0 ? "yükseldi" : "düştü") }
        return period + (change > 0 ? " rose " : " fell ") + (clear ? "clearly" : "slowly")
    }

    /// A day as the big number shows it: its 7-day average (the day's own value where there is none yet).
    public func reading(_ p: TrendsPage.Point, _ lang: Language) -> String? {
        guard let x = p.mean ?? p.value else { return nil }
        return kind == .recovery ? Words.level(Int(x.rounded()), lang) : format(x, lang)
    }

    /// Where the period began and where it is now: "Dönemin başında 41 ms civarındaydı; şimdi 54 ms."
    public func lede(days n: Int, _ lang: Language) -> String? {
        let tr = lang == .tr
        let means = days.suffix(n).compactMap(\.mean)
        guard kind != .recovery, let last = means.last, let first = means.first, means.count >= 14 else { return nil }
        let u = unit.isEmpty ? "" : " " + unit
        return tr ? "Dönemin başında \(format(first, lang))\(u) civarındaydı; şimdi \(format(last, lang))\(u)."
                  : "Around \(format(first, lang))\(u) when the period began; \(format(last, lang))\(u) now."
    }

    /// One day under the finger: "3 Ara · 52 atım/dk · 7 gün ort. 53".
    public func tip(_ p: TrendsPage.Point, date: String, _ lang: Language) -> String {
        let tr = lang == .tr
        var parts = [date]
        if let v = p.value {
            parts.append(kind == .recovery ? Words.level(Recovery.level(v), lang) : format(v, lang) + (unit.isEmpty ? "" : " " + unit))
        }
        if let m = p.mean, kind != .recovery { parts.append((tr ? "7 gün ort. " : "7-day avg ") + format(m, lang)) }
        if p.value == nil && p.mean == nil { parts.append(tr ? "veri yok" : "no data") }
        return parts.joined(separator: " · ")
    }

    /// The period in a sentence, for VoiceOver.
    public func spoken(days n: Int, _ lang: Language) -> String {
        let tr = lang == .tr
        let tail = Array(days.suffix(n))
        let values = tail.compactMap(\.value)
        guard !values.isEmpty else { return tr ? "Veri yok." : "No data." }
        if kind == .recovery {
            let usual = values.filter { abs($0) <= 1 }.count
            return tr ? "Ölçülen \(values.count) sabahın \(Format.trPossessive(usual)) alışılmış aralıkta."
                      : "\(usual) of \(values.count) measured mornings in the usual range."
        }
        let u = unit.isEmpty ? "" : " " + unit
        let lo = values.min()!, hi = values.max()!
        var out = tr ? "En düşük \(format(lo, lang))\(u), en yüksek \(format(hi, lang))\(u)."
                     : "Lowest \(format(lo, lang))\(u), highest \(format(hi, lang))\(u)."
        let s = summary(days: n, lang)
        if let v = s.value { out += tr ? " Son 7 günün ortalaması \(v)\(u)." : " Last 7-day average \(v)\(u)." }
        if let c = s.change { out += " " + c + "." }
        return out
    }

    func format(_ x: Double, _ lang: Language) -> String {
        switch kind {
        case .sleepDuration: return Format.hoursMinutes(x)
        case .vo2max: return Format.number(x, decimals: 1, lang)
        case .recovery: return Format.number(x, decimals: 1, signed: true, lang)
        default: return Format.number(x, lang)
        }
    }

    func formatSigned(_ x: Double, _ lang: Language) -> String {
        Format.number(x, decimals: kind == .vo2max ? 1 : 0, signed: true, lang)
    }
}
