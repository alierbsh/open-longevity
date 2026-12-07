import XCTest
@testable import Engine

/// The direction uses its own random generator, so it cannot match the Python bootstrap number for
/// number; these tests check what it must do instead. The 30-day minus 180-day difference does not
/// depend on the generator: the reference values below are the Python Engine's on the same history.
final class HealthspanDirectionTests: XCTestCase {
    /// Synthetic daily inputs with a small repeating wiggle; `steps` sets the step count per day.
    static func history(_ n: Int, steps: (Int) -> Double) -> [Healthspan.DailyInputs] {
        (0..<n).map { d in
            let w = Double((d * 37) % 11) - 5
            return .init(steps: steps(d) + w * 120, mpa: 25 + w, vpa: 5, strength: d % 3 == 0 ? 45 : 0, sleepHours: 7.2 + w * 0.03,
                         onsetSD7: 40 + w, rhr: 58 + w * 0.2, vo2: d % 10 == 0 ? 45 : nil, kg: d % 7 == 0 ? 80 : nil, valid: true)
        }
    }

    func testStableHistoryHasNoDirection() {
        let r = Healthspan.reading(Self.history(260) { _ in 8000 }, end: 259, age: 35, female: false)
        XCTAssertEqual(r.assessment.state, .full)
        XCTAssertEqual(r.assessment.value!, -0.877295, accuracy: 1e-6)
        XCTAssertNil(r.direction)
    }

    func testSustainedDropReadsWorse() throws {
        let r = Healthspan.reading(Self.history(260) { $0 >= 215 ? 3000 : 9000 }, end: 259, age: 35, female: false)
        let d = try XCTUnwrap(r.direction)
        XCTAssertEqual(d.trend, .worse)
        XCTAssertEqual(d.input, .steps)
        XCTAssertEqual(d.difference, 2.22, accuracy: 0.005)
        XCTAssertEqual(r.assessment.value!, -0.791106, accuracy: 1e-6)
    }

    func testSustainedRiseReadsBetter() throws {
        let r = Healthspan.reading(Self.history(260) { $0 >= 215 ? 11000 : 4000 }, end: 259, age: 35, female: false)
        let d = try XCTUnwrap(r.direction)
        XCTAssertEqual(d.trend, .better)
        XCTAssertEqual(d.input, .steps)
        XCTAssertEqual(d.difference, -0.97, accuracy: 0.005)
        XCTAssertEqual(r.assessment.value!, -0.470426, accuracy: 1e-6)
    }

    func testOneWeekOfChangeIsNotADirection() {
        // Only the last 5 days changed: a week earlier the 30-day reading still matched the 180-day one.
        let r = Healthspan.reading(Self.history(260) { $0 >= 255 ? 3000 : 9000 }, end: 259, age: 35, female: false)
        XCTAssertNil(r.direction)
    }

    func testNeedsHalfAYearOfHistory() {
        let daily = Self.history(150) { $0 >= 100 ? 3000 : 9000 }
        let r = Healthspan.reading(daily, end: 149, age: 35, female: false)
        XCTAssertEqual(r.assessment.state, .early)
        XCTAssertNil(r.direction)
    }

    func testSameDataSameDirection() {
        let daily = Self.history(260) { $0 >= 215 ? 3000 : 9000 }
        let a = Healthspan.direction(daily, end: 259, age: 35, female: false)
        let b = Healthspan.direction(daily, end: 259, age: 35, female: false)
        XCTAssertEqual(a?.difference, b?.difference)
    }

    func testGeneratorIsFixed() {
        var g = SplitMix64(seed: 7)
        let first = (0..<5).map { _ in g.next(below: 30) }
        var h = SplitMix64(seed: 7)
        XCTAssertEqual(first, (0..<5).map { _ in h.next(below: 30) })
        XCTAssertTrue(first.allSatisfy { (0..<30).contains($0) })
    }
}
