import Foundation

/// The engine's clock: seconds since 1970-01-01 00:00 as if local time were UTC. A day is always
/// 86 400 of these seconds; a clock change shows as an hour missing or repeated inside a day.
public enum LocalTime {
    public static func seconds(_ date: Date, in zone: TimeZone = .current) -> Int {
        Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
    }

    /// The instant the wall clock shows as `local` (in a repeated hour, the second time; in a skipped hour,
    /// the instant an hour later on the wall clock).
    public static func date(_ local: Int, in zone: TimeZone = .current) -> Date {
        let first = Date(timeIntervalSince1970: Double(local - zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(local)))))
        return Date(timeIntervalSince1970: Double(local - zone.secondsFromGMT(for: first)))
    }

    /// The midnight that starts the local calendar day holding `date`.
    public static func midnight(_ date: Date, in zone: TimeZone = .current) -> Int {
        let s = seconds(date, in: zone)
        return s - mod(s, 86_400)
    }

    /// The day `date` falls on in a history whose day 0 starts at `firstDay`.
    public static func day(_ date: Date, firstDay: Int, in zone: TimeZone = .current) -> Int {
        floorDiv(seconds(date, in: zone) - firstDay, 86_400)
    }

    static func mod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }
    static func floorDiv(_ a: Int, _ n: Int) -> Int { (a - mod(a, n)) / n }
}
