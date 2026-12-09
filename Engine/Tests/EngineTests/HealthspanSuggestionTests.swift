import XCTest
@testable import Engine

/// "What could I change": a change is named only where the main estimate and every alternative choice
/// agree that it is a gain (research/06, item 11), largest first, at most two.
final class HealthspanSuggestionTests: XCTestCase {
    /// The design's person: steady on most habits, a wide weekly swing in sleep onset, little vigorous activity.
    static let person = Healthspan.Inputs(steps: 10_520, mpa: 158, vpa: 26, strength: 290, sleepHours: 445.0 / 60, onsetSD: 64,
                                          rhr: 58, vo2: 49, kg: 80, kgDefault: false)

    func testTheDesignsTwoLevers() {
        let s = Healthspan.suggestions(Self.person, age: 30, female: false)
        XCTAssertEqual(s.map(\.change), [.regularity, .vigorous])
        XCTAssertEqual(s.map(\.from), [64, 26])
        XCTAssertEqual(s.map(\.to), [34, 56])
        // By hand from the curves: the bridge regularity curve 64 -> 34 and Lee 2022's vigorous curve 26 -> 56, times k / g.
        XCTAssertEqual(s[0].years, 0.3399058139674022, accuracy: 1e-12)
        XCTAssertEqual(s[1].years, 0.22611966035043182, accuracy: 1e-12)
        XCTAssertTrue(s.allSatisfy { $0.least > 0 })
        // Steps (10 500 -> 11 500) gain under 0.1 years here, so they are not named.
    }

    func testWhereTheCurvesPartNothingIsNamed() {
        // Sleep above 7 hours: the device curve is flat, the self-report curve turns up. Strength past 40 minutes:
        // the saturating curve is flat. Neither is named for the design's person.
        let s = Healthspan.suggestions(Self.person, age: 30, female: false)
        XCTAssertFalse(s.contains { $0.change == .sleep || $0.change == .strength })
        // Vigorous minutes past 53.6: Lee's curve still gains from +30 minutes, the device curve is flat.
        var x = Self.person
        x.vpa = 80
        XCTAssertFalse(Healthspan.suggestions(x, age: 30, female: false).contains { $0.change == .vigorous })
        // A swing already at 30 minutes, where both regularity curves are flat.
        x.onsetSD = 30
        XCTAssertFalse(Healthspan.suggestions(x, age: 30, female: false).contains { $0.change == .regularity })
    }

    func testShortSleepLittleStrengthAndFewStepsAreNamed() {
        let x = Healthspan.Inputs(steps: 6200, mpa: 40, vpa: 80, strength: 10, sleepHours: 6, onsetSD: 30, rhr: 62, vo2: 40, kg: 80,
                                  kgDefault: false)
        let s = Healthspan.suggestions(x, age: 30, female: false)
        XCTAssertEqual(s.map(\.change), [.strength, .sleep])
        // Below the top two, steps pass the rule as well.
        XCTAssertEqual(Healthspan.candidates(x, age: 30, female: false).map(\.change), [.strength, .sleep, .steps])
    }

    func testMissingInputsAreNotNamed() {
        var x = Self.person
        x.onsetSD = nil
        x.vpa = nil
        XCTAssertTrue(Healthspan.suggestions(x, age: 30, female: false).isEmpty)
    }

    /// The reading carries the changes only while it has a number.
    func testReadingCarriesThem() {
        let none = Healthspan.DailyInputs(steps: nil, mpa: nil, vpa: nil, strength: nil, sleepHours: nil, onsetSD7: nil, rhr: nil,
                                          vo2: nil, kg: nil, valid: false)
        XCTAssertTrue(Healthspan.reading(Array(repeating: none, count: 40), end: 39, age: 30, female: false).suggestions.isEmpty)
    }
}
