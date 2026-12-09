import XCTest
@testable import Engine

/// Health age = age + the reading's years; under 40 the interval also takes in the young mortality slope.
final class HealthAgeTests: XCTestCase {
    func assessment(_ value: Double?, _ low: Double, _ high: Double) -> Healthspan.Assessment {
        .init(state: .full, value: value, low: low, high: high, contributions: [:], missing: [], early: false)
    }

    func testInFavourUnder40() throws {
        let h = try XCTUnwrap(Healthspan.healthAge(assessment(-1.2, -1.9, -0.8), age: 22))
        XCTAssertEqual(h.value, 20.8, accuracy: 1e-12)
        XCTAssertEqual(h.high, 21.2, accuracy: 1e-12)
        // The far side widens by the young slope: 1.2 more years in quadrature with the model's 0.7.
        XCTAssertEqual(h.low, 22 - 1.2 - (0.7 * 0.7 + 1.2 * 1.2).squareRoot(), accuracy: 1e-12)
        XCTAssertTrue(h.extrapolated)
    }

    func testAgainstUnder40() throws {
        let h = try XCTUnwrap(Healthspan.healthAge(assessment(0.5, 0.1, 1.0), age: 30))
        XCTAssertEqual(h.value, 30.5, accuracy: 1e-12)
        XCTAssertEqual(h.low, 30.1, accuracy: 1e-12)
        XCTAssertEqual(h.high, 30.5 + (0.5 * 0.5 + 0.5 * 0.5).squareRoot(), accuracy: 1e-12)
    }

    func testFromFortyTheModelsInterval() throws {
        let h = try XCTUnwrap(Healthspan.healthAge(assessment(-1.2, -1.9, -0.8), age: 40))
        XCTAssertEqual([h.value, h.low, h.high], [38.8, 38.1, 39.2].map { $0 }, accuracy: 1e-12)
        XCTAssertFalse(h.extrapolated)
    }

    func testNoNumberNoAge() {
        XCTAssertNil(Healthspan.healthAge(assessment(nil, -1, 1), age: 30))
    }
}

private func XCTAssertEqual(_ a: [Double], _ b: [Double], accuracy: Double, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: accuracy, file: file, line: line) }
}
