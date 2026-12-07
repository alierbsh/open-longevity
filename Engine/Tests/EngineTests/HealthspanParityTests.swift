import Foundation
import XCTest
@testable import Engine

/// Compares Healthspan with the Python reference on synthetic inputs (Fixtures/healthspan.json).
final class HealthspanParityTests: XCTestCase {
    struct File: Decodable {
        let model: [ModelCase]
        let plausible: [String: [String: [Double]]]
        let daily: Daily
        let windows: [WindowCase]
    }
    struct InputRow: Decodable {
        let steps, mpa, vpa, strength, sleep_h, sd_onset, rhr, vo2: Double?
        let kg: Double
        let kg_default: Bool

        var inputs: Healthspan.Inputs {
            Healthspan.Inputs(steps: steps, mpa: mpa, vpa: vpa, strength: strength, sleepHours: sleep_h,
                              onsetSD: sd_onset, rhr: rhr, vo2: vo2, kg: kg, kgDefault: kg_default)
        }
    }
    struct ModelCase: Decodable {
        let name: String
        let age: Double
        let female: Bool
        let historyDays: Int
        let input: InputRow
        let expected: Expected
    }
    struct Expected: Decodable {
        let state: String
        let value, lo, hi: Double?
        let contributions: [String: Double?]?
        let missing: [String]?
        let early: Bool
    }
    struct Daily: Decodable {
        let steps, mpa, vpa, strength, sleep_h, sd7_on, rhr, vo2, kg: [Double?]
        let valid: [Bool]
    }
    struct WindowCase: Decodable {
        let end, window: Int
        let expected: InputRow
    }

    func assertClose(_ a: Double?, _ b: Double?, _ what: String) {
        switch (a, b) {
        case (nil, nil): return
        case let (x?, y?): XCTAssertEqual(x, y, accuracy: 1e-9 * max(1, abs(y)), what)
        default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))")
        }
    }

    func load() throws -> File {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "healthspan", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }

    func testAssessmentMatchesPythonReference() throws {
        let file = try load()
        XCTAssertEqual(file.model.count, 8)
        for c in file.model {
            let a = Healthspan.assess(c.input.inputs, age: c.age, female: c.female, historyDays: c.historyDays)
            let e = c.expected
            XCTAssertEqual(a.state.rawValue, e.state, c.name)
            assertClose(a.value, e.value, "\(c.name) value")
            assertClose(a.low, e.lo, "\(c.name) low")
            assertClose(a.high, e.hi, "\(c.name) high")
            XCTAssertEqual(a.early, e.early, "\(c.name) early")
            if let missing = e.missing { XCTAssertEqual(a.missing.map(\.rawValue), missing, "\(c.name) missing") }
            for (key, value) in e.contributions ?? [:] {
                assertClose(a.contributions[Healthspan.Input(rawValue: key)!], value, "\(c.name) \(key)")
            }
        }
    }

    func testPlausibleRangesMatch() throws {
        let file = try load()
        for (key, expected) in file.plausible {
            let p = key.split(separator: "_").map { Double($0)! }
            let got = Healthspan.plausibleYears(age: p[0], female: p[1] == 1, kg: p[2])
            for (input, ends) in expected {
                let g = got[Healthspan.Input(rawValue: input)!]!
                assertClose(g.low, ends[0], "\(key) \(input) low")
                assertClose(g.high, ends[1], "\(key) \(input) high")
            }
        }
    }

    func testWindowMatchesPythonReference() throws {
        let file = try load(), d = file.daily
        let days = d.valid.indices.map { i in
            Healthspan.DailyInputs(steps: d.steps[i], mpa: d.mpa[i], vpa: d.vpa[i], strength: d.strength[i], sleepHours: d.sleep_h[i],
                                   onsetSD7: d.sd7_on[i], rhr: d.rhr[i], vo2: d.vo2[i], kg: d.kg[i], valid: d.valid[i])
        }
        for w in file.windows {
            let got = Healthspan.window(days, end: w.end, window: w.window, female: false), e = w.expected
            let at = "window \(w.end)/\(w.window)"
            assertClose(got.steps, e.steps, "\(at) steps")
            assertClose(got.mpa, e.mpa, "\(at) mpa")
            assertClose(got.vpa, e.vpa, "\(at) vpa")
            assertClose(got.strength, e.strength, "\(at) strength")
            assertClose(got.sleepHours, e.sleep_h, "\(at) sleep")
            assertClose(got.onsetSD, e.sd_onset, "\(at) onset")
            assertClose(got.rhr, e.rhr, "\(at) rhr")
            assertClose(got.vo2, e.vo2, "\(at) vo2")
            assertClose(got.kg, e.kg, "\(at) kg")
            XCTAssertEqual(got.kgDefault, e.kg_default, "\(at) kg default")
        }
    }
}
