import XCTest
@testable import Engine

/// Missing streams never fail: they show up as data states.
final class PipelineRobustnessTests: XCTestCase {
    func testNoDataAtAll() {
        let p = Pipeline(RawData(firstDay: 0, days: 30), age: 30, female: false)
        XCTAssertTrue(p.recovery.allSatisfy { $0.status == .noData })
        XCTAssertTrue(p.sleep.allSatisfy { $0.status == .noData })
        XCTAssertTrue(p.daytime.load.allSatisfy { $0.status == .noData })
        XCTAssertTrue(p.daytime.status.allSatisfy { $0 == .noData })
        XCTAssertTrue(p.monitor.allSatisfy { $0.status == .noData })
        XCTAssertEqual(p.daytime.stillKind, .none)
        XCTAssertEqual(p.healthspan(on: 29).assessment.state, .calibrating)
    }

    func testNoDays() {
        let p = Pipeline(RawData(firstDay: 0, days: 0), age: 30, female: false)
        XCTAssertTrue(p.recovery.isEmpty && p.sleep.isEmpty && p.monitor.isEmpty && p.healthspanDaily.isEmpty)
    }

    func testNoHeartRate() throws {
        var raw = try EngineFixture.load("standard").raw
        raw.heartRate = []
        let p = Pipeline(raw, age: 30, female: false)
        XCTAssertTrue(p.recovery.allSatisfy { $0.status == .noData }, "no sleeping heart rate")
        XCTAssertGreaterThan(p.sleep.filter { $0.status == .full }.count, 50, "sleep does not need heart rate")
        XCTAssertTrue(p.daytime.load.allSatisfy { $0.status == .noData })
        XCTAssertTrue(p.daytime.dayRHR.allSatisfy { $0 == nil })
        XCTAssertTrue(p.healthspanDaily.allSatisfy { !$0.valid && $0.mpa == nil })
        XCTAssertNotEqual(p.healthspan(on: raw.days - 1).assessment.state, .calibrating, "nights still count as history")
    }

    func testNoSleepNoWorkouts() throws {
        var raw = try EngineFixture.load("standard").raw
        raw.sleep = []
        raw.workouts = []
        let p = Pipeline(raw, age: 30, female: false)
        XCTAssertTrue(p.nights.main.allSatisfy { $0 == nil })
        XCTAssertTrue(p.sleep.allSatisfy { $0.status == .noData })
        XCTAssertNotNil(p.daytime.dayRHR.compactMap { $0 }.first, "waking day falls back to 07:00-22:00")
        XCTAssertTrue(p.healthspanDaily.allSatisfy { $0.strength == nil && $0.vpa == nil })
    }
}
