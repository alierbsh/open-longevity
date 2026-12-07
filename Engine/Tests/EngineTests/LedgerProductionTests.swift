import XCTest
@testable import Engine
import SyntheticHealth

/// The ledger as the app runs it: globals start from the formula and follow the data; the past keeps
/// what it was computed with.
final class LedgerProductionTests: XCTestCase {
    static let person = SyntheticHealth(days: 120, seed: 2)

    func testFirstImportMatchesTheBatchWhereNothingGlobalMoves() {
        let raw = Self.person.raw
        let batch = Pipeline(raw, age: 30, female: false)
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        XCTAssertEqual(ledger.boundary, batch.nights.boundary, accuracy: 1e-12)
        XCTAssertEqual(ledger.advance(to: raw.days - 1, age: 30, female: false) { raw.slice($0, count: raw.days) }, .kept)
        let p = Pipeline(ledger, age: 30, female: false)
        // Nights, Recovery, Sleep and the anchor do not depend on values the whole history decides.
        for d in 0..<raw.days {
            XCTAssertEqual(p.nights.main[d], batch.nights.main[d], "day \(d)")
            assertClose(p.recovery[d].composite, batch.recovery[d].composite, "day \(d) recovery")
            assertClose(p.sleep[d].sri14, batch.sleep[d].sri14, "day \(d) sri")
            assertClose(p.daytime.anchor[d], batch.daytime.anchor[d], "day \(d) anchor")
            assertClose(p.daytime.load[d].load, batch.daytime.load[d].load, "day \(d) load")
        }
        XCTAssertEqual(ledger.globals.stillKind, batch.daytime.stillKind)
        // Workout thirds settle as workouts accumulate: early days may differ, later ones agree.
        let same = (40..<raw.days - 1).filter { p.daytime.dayRHR[$0] == batch.daytime.dayRHR[$0] }.count
        XCTAssertGreaterThan(Double(same) / Double(raw.days - 41), 0.9)
        let a = p.healthspan(on: raw.days - 1, direction: false).assessment.value!
        let b = batch.healthspan(on: raw.days - 1, direction: false).assessment.value!
        XCTAssertEqual(a, b, accuracy: 0.05)
    }

    func testDailyStepsGiveTheSameAsOneImport() {
        let raw = Self.person.raw
        var once = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        once.advance(to: 89, age: 30, female: false) { raw.slice($0, count: raw.days) }
        var daily = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        for today in 0...89 { daily.advance(to: today, age: 30, female: false) { raw.slice($0, count: raw.days) } }
        XCTAssertEqual(once.days, daily.days)
    }

    func testMaximumHeartRateAppliesForwardOnly() throws {
        var raw = Self.person.raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        ledger.advance(to: 59, age: 30, female: false) { raw.slice($0, count: raw.days) }
        let before = ledger.days
        XCTAssertFalse(ledger.globals.hrMaxObserved)
        // Three hard sessions peak above the formula (208 - 0.7 * 30 = 187).
        for (i, peak) in [196.0, 198.0, 200.0].enumerated() {
            let start = raw.firstDay + (61 + i) * 86_400 + 18 * 3600
            raw.workouts.append(.init(activity: "Running", start: start, end: start + 1800, minutes: 30, hrAvg: 170, hrMax: peak, zones: nil))
        }
        raw.workouts.sort { $0.start < $1.start }
        ledger.advance(to: 89, age: 30, female: false) { raw.slice($0, count: raw.days) }
        XCTAssertEqual(ledger.globals.hrMax, 196)
        XCTAssertTrue(ledger.globals.hrMaxObserved)
        for d in 0..<59 { XCTAssertEqual(ledger.days[d], before[d], "day \(d) keeps what it was computed with") }
        let batch = Pipeline(raw, age: 30, female: false)
        XCTAssertEqual(batch.daytime.hrMax, 196)
        let p = Pipeline(ledger, age: 30, female: false)
        assertClose(p.daytime.load[80].load, batch.daytime.load[80].load, "after the change the new maximum is used")
        XCTAssertNotEqual(p.daytime.load[30].load, batch.daytime.load[30].load, "before it, the old one stays")
    }

    func testMovedSleepScheduleAsksForARebuild() {
        var raw = SyntheticHealth(days: 40, seed: 5).raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        let usual = ledger.boundary
        // From now on the person sleeps four hours later (night shifts).
        raw.sleep = raw.sleep.map { .init(start: $0.start + 4 * 3600, end: $0.end + 4 * 3600, stage: $0.stage, source: $0.source) }
        guard case let .rebuild(b) = ledger.advance(to: 39, age: 30, female: false, raw: { raw.slice($0, count: raw.days) }) else {
            return XCTFail("a four-hour move must ask for a rebuild")
        }
        XCTAssertEqual(Stats.mod(b - usual, 24), 4, accuracy: 0.5)
    }

    func testSaveAndLoad() throws {
        let raw = SyntheticHealth(days: 30, seed: 6).raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        ledger.advance(to: 29, age: 30, female: false) { raw.slice($0, count: raw.days) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try ledger.save(to: url)
        let back = try Ledger.load(from: url)
        XCTAssertEqual(back.days, ledger.days)
        XCTAssertEqual(back.globals, ledger.globals)
        XCTAssertEqual(back.seen, ledger.seen)
    }
}
