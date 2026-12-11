import Engine

/// What the engine needs to know about the person.
public struct Profile: Sendable, Codable, Equatable {
    public var age: Double
    public var female: Bool

    public init(age: Double, female: Bool) {
        self.age = age; self.female = female
    }
}

/// Keeps the day ledger up to date from a reader that is asynchronous (HealthKit) while the ledger asks
/// for samples synchronously: the days it will ask for are read first, in one go.
///
/// `fetch(lo...hi)` reads calendar days lo through hi of a history whose day 0 starts at the ledger's
/// first day (lo can be -1, the evening before day 0), numbered from that first day.
public enum LedgerSync {
    /// Days read at the first import: the Healthspan window (180 days), its 6-month direction and the
    /// baselines before it, with room.
    public static let historyDays = 400
    /// Days read before the first day `advance` fills: the night before and the records used as context.
    public static let margin = Ledger.contextDays + 2

    /// Whether a saved ledger can be brought up to `today` at all: not when the clock now says a day before its
    /// first day (a date set back past the history, or a history built while the clock was set ahead). Then the
    /// ledger is built again from Health, as on the first run.
    public static func usable(_ ledger: Ledger, today: Int) -> Bool { today >= 0 }

    /// A new ledger from the whole history. If the sleep schedule moved during it, built once more with
    /// the boundary the nights point to.
    public static func start(firstDay: Int, today: Int, profile: Profile,
                             fetch: (ClosedRange<Int>) async throws -> RawData) async throws -> Ledger {
        let raw = try await fetch(-1...(today + 1))
        var ledger = Ledger(firstDay: firstDay, sleep: raw.sleep, age: profile.age)
        let boundary = ledger.advance(to: today, age: profile.age, female: profile.female) { raw.slice($0, count: today + 1) }
        if case .rebuild(let b) = boundary {
            ledger = Ledger(firstDay: firstDay, boundary: b, age: profile.age)
            ledger.advance(to: today, age: profile.age, female: profile.female) { raw.slice($0, count: today + 1) }
        }
        return ledger
    }

    /// The saved ledger brought up to `today`, reading only the days it asks for. When a recomputation
    /// reaches further back than was read, the step is redone from the saved ledger with the wider window.
    /// nil when the sleep schedule moved, or when the clock now says a day further back than the days read for an
    /// update (a date set back): build the ledger again with `start`.
    public static func advance(_ ledger: Ledger, to today: Int, profile: Profile,
                               fetch: (ClosedRange<Int>) async throws -> RawData) async throws -> Ledger? {
        var lo = max(-1, (ledger.lastFilledDay ?? 0) - margin)
        guard usable(ledger, today: today), lo <= today + 1 else { return nil }
        while true {
            let raw = try await fetch(lo...(today + 1))
            var next = ledger
            var reach = lo
            let boundary = next.advance(to: today, age: profile.age, female: profile.female) { range in
                reach = min(reach, range.lowerBound)
                return raw.slice(range, count: today + 1)
            }
            if reach < lo {
                lo = reach
                continue
            }
            if case .rebuild = boundary { return nil }
            return next
        }
    }
}
