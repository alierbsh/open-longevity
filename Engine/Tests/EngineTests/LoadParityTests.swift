import Foundation
import XCTest
@testable import Engine

/// Compares Load with the Python reference on synthetic heart rate and workouts (Fixtures/load.json).
final class LoadParityTests: XCTestCase {
    struct File: Decodable { let cases: [Case] }
    struct Case: Decodable {
        let name: String
        let input: Input
        let expected: Expected
    }
    struct Workout: Decodable {
        let start, end: Int
        let minutes: Double
        let hrAvg, hrMax: Double?
    }
    struct Input: Decodable {
        let firstDay, days: Int
        let age: Double
        let anchor: [Double]
        let t: [Int]
        let bpm: [Double]
        let workouts: [Workout]
    }
    struct Expected: Decodable {
        let hrMax: Double
        let hrMaxObserved: Bool
        let load, week, lo, mid, hi, todayLo, todayHi: [Double?]
        let workouts, outside: [Double]
        let n: [Int]
        let label: [Int?]
        let state: [String]
    }

    func assertClose(_ a: Double?, _ b: Double?, _ what: String) {
        switch (a, b) {
        case (nil, nil): return
        case let (x?, y?): XCTAssertEqual(x, y, accuracy: 1e-9 * max(1, abs(y)), what)
        default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))")
        }
    }

    func testMatchesPythonReference() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "load", withExtension: "json", subdirectory: "Fixtures"))
        let cases = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
        XCTAssertEqual(cases.count, 2)
        for c in cases {
            let inp = c.input, e = c.expected
            let hr = zip(inp.t, inp.bpm).map { Load.HeartRate(time: inp.firstDay + $0, bpm: $1) }
            let workouts = inp.workouts.map {
                Load.Workout(start: inp.firstDay + $0.start, end: inp.firstDay + $0.end, minutes: $0.minutes, hrAvg: $0.hrAvg, hrMax: $0.hrMax)
            }
            let max = Load.maxHeartRate(formula: Load.maxHeartRateTanaka(age: inp.age), sessionPeaks: workouts.compactMap(\.hrMax))
            XCTAssertEqual(max.value, e.hrMax, accuracy: 1e-12)
            XCTAssertEqual(max.observed, e.hrMaxObserved)
            let days = Load.days(firstDay: inp.firstDay, count: inp.days, heartRate: hr, workouts: workouts,
                                 anchor: inp.anchor, hrMax: max.value)
            XCTAssertGreaterThan(days.compactMap(\.label).count, 40, c.name)
            for (i, d) in days.enumerated() {
                let at = "\(c.name) day \(i)"
                assertClose(d.load, e.load[i], "\(at) load")
                assertClose(d.workouts, e.workouts[i], "\(at) workouts")
                assertClose(d.outside, e.outside[i], "\(at) outside")
                assertClose(d.week, e.week[i], "\(at) week")
                assertClose(d.bandLow, e.lo[i], "\(at) band low")
                assertClose(d.bandMid, e.mid[i], "\(at) band mid")
                assertClose(d.bandHigh, e.hi[i], "\(at) band high")
                XCTAssertEqual(d.bandCount, e.n[i], "\(at) n")
                XCTAssertEqual(d.label, e.label[i], "\(at) label")
                assertClose(d.todayLow, e.todayLo[i], "\(at) today low")
                assertClose(d.todayHigh, e.todayHi[i], "\(at) today high")
                XCTAssertEqual(d.status.rawValue, e.state[i], "\(at) status")
            }
        }
    }

    func testObservedMaximumOnlyRaisesTheFormula() {
        XCTAssertEqual(Load.maxHeartRate(formula: 190, sessionPeaks: [195, 199, 193, 180]).value, 193)
        XCTAssertEqual(Load.maxHeartRate(formula: 190, sessionPeaks: [195, 199]).value, 190)
        XCTAssertEqual(Load.maxHeartRate(formula: 190, sessionPeaks: [195, 199, 185]).value, 190)
    }
}
