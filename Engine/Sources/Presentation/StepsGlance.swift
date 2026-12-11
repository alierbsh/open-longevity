import Foundation

/// Today's steps for the widgets, read straight from Health by the widget (the count changes all day): the count
/// so far, what a usual day had by this time, a usual whole day and the last seven days. The person's own days
/// are the measure, as everywhere in the app; there is no goal.
public struct StepsGlance: Sendable, Codable, Equatable {
    /// Wall-clock seconds (local time numbered as if it were UTC) of the reading.
    public let read: Int
    public let count: Double
    /// Median of the last 28 days' steps from midnight to this time of day (at least 7 days with steps).
    public let usualByNow: Double?
    /// Median of the last 28 days' totals (at least 7 days with steps).
    public let usualDay: Double?
    /// The last 7 days' totals, oldest first, ending with today so far.
    public let week: [Double?]

    public static let usualDays = 28
    public static let usualMin = 7

    /// `hours`: hourly step sums, oldest first: 24 for each of the previous days, then today's hours up to and
    /// including the current one (nil: nothing recorded). `now`: wall-clock seconds of the reading.
    public init(hours: [Double?], now: Int) {
        // Only counts a phone could make; anything else (not finite, negative, absurd) is no reading.
        let hours = hours.map { h in h.flatMap { $0.isFinite && $0 >= 0 && $0 <= 100_000 ? $0 : nil } }
        read = now
        let second = ((now % 86_400) + 86_400) % 86_400
        let hour = second / 3600, fraction = Double(second % 3600) / 3600
        let todayCount = min(hour + 1, hours.count)
        let today = Array(hours.suffix(todayCount))
        count = today.compactMap { $0 }.reduce(0, +)
        let past = Array(hours.dropLast(todayCount))
        let days = stride(from: past.count % 24, to: past.count, by: 24).map { Array(past[$0..<min($0 + 24, past.count)]) }
        let recent = Array(days.suffix(Self.usualDays)).filter { $0.contains { ($0 ?? 0) > 0 } }
        func median(_ v: [Double]) -> Double? {
            guard v.count >= Self.usualMin else { return nil }
            let s = v.sorted()
            return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        usualByNow = median(recent.map { d in
            d.prefix(hour).compactMap { $0 }.reduce(0, +) + (hour < d.count ? (d[hour] ?? 0) * fraction : 0)
        })
        usualDay = median(recent.map { $0.compactMap { $0 }.reduce(0, +) })
        let totals: [Double?] = days.suffix(6).map { d in d.contains { $0 != nil } ? d.compactMap { $0 }.reduce(0, +) : nil }
        week = Array(repeating: nil, count: max(0, 6 - totals.count)) + totals + [count]
    }

    /// "6214" (the app's numbers: thousands grouped from 10 000 on).
    public func countText(_ lang: Language) -> String { Format.number(count, lang) }

    /// "bu saate kadar alışılmış 5100" / "usual by now 5100"; before seven days, how the usual forms.
    public func detail(_ lang: Language) -> String {
        let tr = lang == .tr
        guard let u = usualByNow else { return tr ? "alışılmış 7 günde oluşur" : "usual forms after 7 days" }
        return (tr ? "bu saate kadar alışılmış " : "usual by now ") + Format.number(u, lang)
    }

    /// Short for the lock screen: "alışılmış 5100" / "usual 5100".
    public func shortDetail(_ lang: Language) -> String? {
        usualByNow.map { (lang == .tr ? "alışılmış " : "usual ") + Format.number($0, lang) }
    }

    /// Today so far as a share of a usual whole day (the ring of the round lock-screen widget), up to 1.
    public var dayShare: Double? {
        guard let u = usualDay, u > 0 else { return nil }
        return min(count / u, 1)
    }

    /// Whether the reading is from the day `now` falls in.
    public func isToday(now: Int) -> Bool { Self.day(read) == Self.day(now) }

    /// When it was read: "14:05", or "dün 22:10" / "yesterday 22:10".
    public func readText(now: Int, _ lang: Language) -> String {
        let clock = Format.clock(read)
        return isToday(now: now) ? clock : (lang == .tr ? "dün " : "yesterday ") + clock
    }

    /// Under the 7 bars: the first day's short name and "bugün" / "today".
    public func dayLabels(_ lang: Language) -> (first: String, last: String) {
        (Format.weekdaysShort[lang]![Format.Day((Self.day(read) - 6) * 86_400).weekday], lang == .tr ? "bugün" : "today")
    }

    static func day(_ t: Int) -> Int { t >= 0 ? t / 86_400 : (t - 86_399) / 86_400 }
}
