import Foundation
import XCTest
@testable import Engine
import Presentation
import SyntheticHealth
@testable import Sync

final class LocalTimeTests: XCTestCase {
    let istanbul = TimeZone(identifier: "Europe/Istanbul")!, berlin = TimeZone(identifier: "Europe/Berlin")!

    func utc(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testIstanbul() {
        let d = utc("2026-12-10T05:15:00Z")                       // 08:15 in Istanbul
        let local = LocalTime.seconds(d, in: istanbul)
        XCTAssertEqual(local, Int(d.timeIntervalSince1970) + 3 * 3600)
        XCTAssertEqual(LocalTime.date(local, in: istanbul), d)
        let midnight = LocalTime.midnight(d, in: istanbul)
        XCTAssertEqual(local - midnight, (8 * 60 + 15) * 60)
        XCTAssertEqual(LocalTime.day(d, firstDay: midnight - 3 * 86_400, in: istanbul), 3)
    }

    /// A clock change is an hour missing or repeated inside a day of 86 400 engine seconds.
    func testClockChanges() {
        let before = utc("2026-03-29T00:30:00Z"), after = utc("2026-03-29T01:30:00Z")   // 01:30 CET, 03:30 CEST
        XCTAssertEqual(LocalTime.seconds(after, in: berlin) - LocalTime.seconds(before, in: berlin), 2 * 3600)
        XCTAssertEqual(LocalTime.midnight(before, in: berlin), LocalTime.midnight(after, in: berlin))
        for d in [before, after, utc("2026-07-01T12:00:00Z"), utc("2026-10-25T01:30:00Z")] {
            XCTAssertEqual(LocalTime.date(LocalTime.seconds(d, in: berlin), in: berlin), d)
        }
        // 02:30 happens twice on 25 October: both read as the same wall-clock second, which maps back to the second.
        let first = utc("2026-10-25T00:30:00Z"), second = utc("2026-10-25T01:30:00Z")
        XCTAssertEqual(LocalTime.seconds(first, in: berlin), LocalTime.seconds(second, in: berlin))
        XCTAssertEqual(LocalTime.date(LocalTime.seconds(first, in: berlin), in: berlin), second)
    }
}

final class SyncTests: XCTestCase {
    static let person = SyntheticHealth(days: 120, seed: 2)
    static let profile = Profile(age: 30, female: false)

    func testStartIsTheLedgersFirstImport() async throws {
        let raw = Self.person.raw
        var asked: [ClosedRange<Int>] = []
        let ledger = try await LedgerSync.start(firstDay: raw.firstDay, today: 89, profile: Self.profile) { range in
            asked.append(range)
            return raw.slice(range, count: 90)
        }
        var direct = Ledger(firstDay: raw.firstDay, sleep: raw.slice(-1...90, count: 90).sleep, age: 30)
        direct.advance(to: 89, age: 30, female: false) { raw.slice($0, count: 90) }
        XCTAssertEqual(asked, [-1...90])
        XCTAssertEqual(ledger.days, direct.days)
        XCTAssertEqual(ledger.nights, direct.nights)
        XCTAssertEqual(ledger.lastFilledDay, 89)
    }

    func testAdvanceReadsOnlyWhatItNeedsAndMatchesDailySteps() async throws {
        let raw = Self.person.raw
        let start = try await LedgerSync.start(firstDay: raw.firstDay, today: 89, profile: Self.profile) { raw.slice($0, count: 90) }
        var asked: [ClosedRange<Int>] = []
        let next = try await LedgerSync.advance(start, to: 95, profile: Self.profile) { range in
            asked.append(range)
            return raw.slice(range, count: 96)
        }
        var direct = start
        direct.advance(to: 95, age: 30, female: false) { raw.slice($0, count: 96) }
        XCTAssertEqual(asked, [(89 - LedgerSync.margin)...96])
        XCTAssertEqual(try XCTUnwrap(next).days, direct.days)
    }

    func testBoardInBothLanguages() throws {
        let raw = Self.person.raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        ledger.advance(to: 119, age: 30, female: false) { raw.slice($0, count: 120) }
        for lang in Language.allCases {
            let board = Board(ledger, profile: Self.profile, day: 119, updatedAt: raw.firstDay + 119 * 86_400 + 7 * 3600, shifts: 50, lang)
            XCTAssertEqual(board.day, 119)
            XCTAssertFalse(board.today.sentence.isEmpty)
            XCTAssertNotNil(board.healthspan.value)
            XCTAssertEqual(board.trends.habits.count, Effects.Habit.allCases.count)
            XCTAssertEqual(board.glance.day, 119)
            // The widget gets the app's language, the week's bars and the health age the page shows.
            XCTAssertEqual(board.glance.lang, lang)
            XCTAssertEqual(board.glance.loadDays?.count, 7)
            XCTAssertEqual(board.glance.age, 30)
            XCTAssertEqual(board.glance.healthAgeText(lang)?.value, board.healthspan.value)
            if let axis = board.glance.healthAxis {
                XCTAssertTrue(axis.low <= axis.estimate && axis.estimate <= axis.high)
            } else {
                XCTFail("no axis")
            }
            XCTAssertNotNil(board.glance.sleepOnset)
            // Numbers on widgets are the person's choice: without it the summary is the board's own, with places
            // only; with it each row carries the number Today writes.
            XCTAssertEqual(board.glance(numbers: false), board.glance)
            XCTAssertEqual(board.glance.marks?.compactMap(\.value), [])
            let rows = try XCTUnwrap(board.trail?.nights.last?.measures)
            XCTAssertEqual(board.glance(numbers: true).marks?.map(\.value), rows.map(\.value))
            XCTAssertEqual(board.glance(numbers: true).marks?.map(\.dot), board.glance.marks?.map(\.dot))
            // Healthspan's direction chart: a reading a week, oldest first, with its months.
            let trend = try XCTUnwrap(board.healthspan.trend)
            XCTAssertGreaterThan(trend.count, 5)
            XCTAssertEqual(trend.last?.daysAgo, 0)
            XCTAssertEqual(board.healthspan.trendLabels?.count, 3)
            XCTAssertTrue(trend.allSatisfy { $0.low <= $0.favor && $0.favor <= $0.high })
            // The first run's last page.
            XCTAssertEqual(board.preparation?.rows.count, 5)
            let copy = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
            XCTAssertEqual(copy.today.sentence, board.today.sentence)
            XCTAssertEqual(copy.glance, board.glance)
            // Healthspan's weeks under the finger.
            XCTAssertEqual(board.healthspan.trendTips?.count, trend.count)
            XCTAssertNotNil(board.healthspan.trendSummary)
        }
    }

    /// The day pill: an earlier day's Today and detail pages, worded for that day.
    /// The Recovery page's rows say what Today's rows say: the same side, and "well" beyond two spreads.
    func testInputRowsCarryTodaysSide() throws {
        let person = SyntheticHealth(days: 200, seed: 7)
        let p = Pipeline(person.raw, age: 30, female: false)
        var seen = Set<Int>()
        for day in stride(from: 60, to: 200, by: 10) {
            let board = Board(p, workouts: person.raw.workouts, firstDay: person.raw.firstDay, day: day, updatedAt: nil, .en)
            let night = try XCTUnwrap(Trail(p, firstDay: person.raw.firstDay, day: day, .en).nights.last)
            for (row, measure) in zip(board.details.recovery.inputs, night.measures) {
                XCTAssertEqual(row.side, measure.side, "\(row.name) on day \(day)")
                guard let side = row.side else { continue }
                seen.insert(side)
                let far = row.zone == .far
                let expected = side == 0 ? "usual" : (far ? "well " : "") + (side > 0 ? "above" : "below") + " usual"
                XCTAssertEqual(row.tag, expected)
            }
        }
        // The sample person's nights fall on every side over these weeks.
        XCTAssertEqual(seen, [-1, 0, 1])
    }

    func testDayPages() throws {
        let raw = Self.person.raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        ledger.advance(to: 119, age: 30, female: false) { raw.slice($0, count: 120) }
        let history = History(ledger, profile: Self.profile, today: 119)
        XCTAssertLessThan(history.earliest, 10)
        let yesterday = history.page(118, .tr)
        XCTAssertEqual(yesterday.day, 118)
        XCTAssertEqual(yesterday.today.title, "Dün")
        XCTAssertEqual(yesterday.details.recovery.subtitle, "O sabah · önceki gecenin ana uykusundan")
        XCTAssertEqual(yesterday.details.load.todayTitle, "O gün")
        XCTAssertFalse(yesterday.details.load.weekLabels.contains("Bugün"))
        let earlier = history.page(110, .en)
        XCTAssertEqual(earlier.today.title, Format.dayMonth(raw.firstDay + 110 * 86_400, .en))
        XCTAssertTrue(earlier.today.hero.morning?.hasPrefix("woke ") ?? true)
        // The same day as the board's own pages, apart from the wording.
        let board = Board(ledger, profile: Self.profile, day: 119, updatedAt: nil, shifts: 20, .tr)
        let same = history.page(119, .tr)
        XCTAssertEqual(same.today.sentence, board.today.sentence)
        XCTAssertEqual(same.details.sleep.duration, board.details.sleep.duration)
        XCTAssertNotNil(history.night(of: 118))
    }

    func testGlanceFile() throws {
        let raw = Self.person.raw
        let p = Pipeline(raw, age: 30, female: false)
        let g = Glance(p.snapshot(on: 100), updated: 42)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + GlanceFile.name)
        try GlanceFile.write(g, to: url)
        XCTAssertEqual(GlanceFile.read(from: url), g)
        XCTAssertNil(GlanceFile.read(from: url.appendingPathExtension("missing")))
    }
}
