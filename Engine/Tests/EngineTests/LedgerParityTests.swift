import XCTest
@testable import Engine

/// The day ledger, filled one day at a time from three-day slices of raw data, against the batch
/// pipeline over the whole history, with the values the whole history decides taken from the batch.
final class LedgerParityTests: XCTestCase {
    static func globals(_ raw: RawData, batch: Pipeline, female: Bool) -> Daytime.Globals {
        var g = Daytime.globals(raw, nights: batch.nights, dayTable: batch.dayTable, age: batch.age)
        Daytime.thirds(&g, raw, anchor: batch.daytime.anchor, female: female)
        return g
    }

    /// Fills a ledger the way the app will: every morning yesterday and today.
    static func ledger(_ raw: RawData, batch: Pipeline, female: Bool, globals: Daytime.Globals? = nil) -> Ledger {
        var ledger = Ledger(firstDay: raw.firstDay, boundary: batch.nights.boundary,
                            globals: globals ?? Self.globals(raw, batch: batch, female: female))
        for d in 0..<raw.days {
            ledger.update(max(d - 1, 0)...d, today: d, female: female) { raw.slice($0, count: d + 1) }
        }
        return ledger
    }

    func assertSame(_ a: Pipeline, _ b: Pipeline, _ name: String) {
        let today = a.recovery.count - 1
        for d in a.recovery.indices {
            let at = "\(name) day \(d)"
            // The ledger's last day is today, still going: its waking day runs to the latest sample, where the
            // batch (like the reference) waits for the next night's onset.
            if d == today {
                XCTAssertTrue(b.daytime.dayRHR[d] == nil || a.daytime.dayRHR[d] != nil, "\(at) today is open")
            }
            assertClose(a.recovery[d].composite, b.recovery[d].composite, "\(at) recovery")
            XCTAssertEqual(a.recovery[d].status, b.recovery[d].status, at)
            assertClose(a.sleep[d].sri14, b.sleep[d].sri14, "\(at) sri")
            assertClose(a.sleep[d].typical, b.sleep[d].typical, "\(at) typical")
            assertClose(a.sleep[d].balanceTypical, b.sleep[d].balanceTypical, "\(at) balance")
            assertClose(a.sleep[d].onsetSD14, b.sleep[d].onsetSD14, "\(at) onset sd")
            XCTAssertEqual(a.sleep[d].broken, b.sleep[d].broken, at)
            XCTAssertEqual(a.sleep[d].status, b.sleep[d].status, at)
            assertClose(a.daytime.anchor[d], b.daytime.anchor[d], "\(at) anchor")
            if d < today {
                assertClose(a.daytime.sedP10[d], b.daytime.sedP10[d], "\(at) sed p10")
            }
            assertClose(a.daytime.load[d].load, b.daytime.load[d].load, "\(at) load")
            assertClose(a.daytime.load[d].bandLow, b.daytime.load[d].bandLow, "\(at) band")
            XCTAssertEqual(a.daytime.load[d].label, b.daytime.load[d].label, at)
            if d < today {
                assertClose(a.daytime.dayRHR[d], b.daytime.dayRHR[d], "\(at) day rhr")
                XCTAssertEqual(a.daytime.stripEpisodes[d], b.daytime.stripEpisodes[d], "\(at) strip")
                XCTAssertEqual(a.daytime.status[d], b.daytime.status[d], at)
            }
            assertClose(a.daytime.eveningZ[d], b.daytime.eveningZ[d], "\(at) evening")
            assertClose(Double(a.monitor[d].vitals), Double(b.monitor[d].vitals), "\(at) vitals")
            XCTAssertEqual(a.monitor[d].flag, b.monitor[d].flag, at)
            XCTAssertEqual(a.healthspanDaily[d], b.healthspanDaily[d], "\(at) healthspan inputs")
        }
        for d in [a.recovery.count - 1, a.recovery.count / 2] {
            let x = a.healthspan(on: d, direction: false), y = b.healthspan(on: d, direction: false)
            assertClose(x.assessment.value, y.assessment.value, "\(name) healthspan \(d)")
        }
    }

    func testDayByDayEqualsBatch() throws {
        for name in EngineParityTests.profiles {
            let f = try EngineFixture.load(name)
            let raw = f.raw
            let batch = Pipeline(raw, age: f.input.age, female: f.input.female)
            let ledger = Self.ledger(raw, batch: batch, female: f.input.female)
            assertSame(Pipeline(ledger, age: f.input.age, female: f.input.female), batch, name)
        }
    }

    /// Health writes a day's resting heart rate late: updating that day (and its context) brings the
    /// ledger back to what the batch computes on the complete data.
    func testLateDataUpdatesTheDayAndItsContext() throws {
        let f = try EngineFixture.load("standard")
        let full = f.raw
        let batch = Pipeline(full, age: f.input.age, female: f.input.female)
        var partial = full
        let day40 = (full.firstDay + 40 * 86_400)..<(full.firstDay + 41 * 86_400)
        partial.restingHeartRate.removeAll { day40.contains($0.time) }
        XCTAssertLessThan(partial.restingHeartRate.count, full.restingHeartRate.count)
        var ledger = Self.ledger(partial, batch: batch, female: f.input.female,
                                 globals: Self.globals(full, batch: batch, female: f.input.female))
        let before = Pipeline(ledger, age: f.input.age, female: f.input.female)
        XCTAssertNotEqual(before.daytime.anchor[45], batch.daytime.anchor[45], "the missing value moves the anchor")
        ledger.update(40...40, today: full.days - 1, female: f.input.female) { full.slice($0, count: full.days) }
        assertSame(Pipeline(ledger, age: f.input.age, female: f.input.female), batch, "late data")
    }

    /// The ledger is what the app keeps on disk: a decoded copy goes on exactly like the original.
    func testCodableRoundTrip() throws {
        let f = try EngineFixture.load("defects")
        let raw = f.raw
        let batch = Pipeline(raw, age: f.input.age, female: f.input.female)
        let g = Self.globals(raw, batch: batch, female: f.input.female)
        var ledger = Ledger(firstDay: raw.firstDay, boundary: batch.nights.boundary, globals: g)
        for d in 0..<60 { ledger.update(max(d - 1, 0)...d, today: d, female: f.input.female) { raw.slice($0, count: d + 1) } }
        var copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(copy.days, ledger.days)
        for d in 60..<raw.days { copy.update(max(d - 1, 0)...d, today: d, female: f.input.female) { raw.slice($0, count: d + 1) } }
        assertSame(Pipeline(copy, age: f.input.age, female: f.input.female), batch, "round trip")
        let size = try JSONEncoder().encode(copy).count
        XCTAssertLessThan(size, 2_000 * raw.days, "a few kilobytes a day")
    }
}
