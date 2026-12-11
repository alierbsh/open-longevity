import Engine
import Foundation
import Presentation
import Sync
import SyntheticHealth
import XCTest

/// The phone's clock can go back (a date set by hand, a trip west). An update then must not stop the app: a few days
/// back the saved ledger is brought to the earlier day, further back it is built again from Health, and before its
/// first day it is not used at all (the app builds a new one, as on the first run).
final class ClockTests: XCTestCase {
    static let person = SyntheticHealth(days: 160, seed: 3)

    /// What the app's update does with a saved ledger once the clock says `today` (numbered from its first day).
    func update(_ saved: Ledger, today: Int) async throws -> Ledger {
        let raw = Self.person.raw
        let profile = Profile(age: 30, female: false)
        if let next = try await LedgerSync.advance(saved, to: today, profile: profile, fetch: { raw.slice($0, count: today + 1) }) {
            return next
        }
        return try await LedgerSync.start(firstDay: saved.firstDay, today: today, profile: profile) { raw.slice($0, count: today + 1) }
    }

    func testClockGoesBack() async throws {
        let raw = Self.person.raw
        let profile = Profile(age: 30, female: false)
        let saved = try await LedgerSync.start(firstDay: raw.firstDay, today: 159, profile: profile) { raw.slice($0, count: 160) }
        for back in [1, 12, LedgerSync.margin + 2, 125] {
            let today = 159 - back
            XCTAssertTrue(LedgerSync.usable(saved, today: today))
            let ledger = try await update(saved, today: today)
            let history = History(ledger, profile: profile, today: today)
            let board = Board(history.pipeline, workouts: ledger.workouts, firstDay: ledger.firstDay, day: today, updatedAt: nil,
                              shifts: 5, .en)
            XCTAssertEqual(board.day, today, "back \(back)")
            _ = history.page(max(today - 1, history.earliest), .tr)
        }
        XCTAssertFalse(LedgerSync.usable(saved, today: -1), "before the ledger's first day it is built again")
        let none = try await LedgerSync.advance(saved, to: -3, profile: profile, fetch: { _ in
            XCTFail("nothing is read for a day before the history")
            return raw
        })
        XCTAssertNil(none)
    }
}
