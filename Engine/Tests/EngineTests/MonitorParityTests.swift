import Foundation
import XCTest
@testable import Engine

/// Compares the Health monitor with the Python reference on synthetic vitals (Fixtures/monitor.json).
final class MonitorParityTests: XCTestCase {
    struct File: Decodable { let cases: [Case] }
    struct Case: Decodable {
        let name: String
        let input: Input
        let expected: [String: Column]
    }
    struct Input: Decodable {
        let earliest: Int?
        let sleepHR, resp, wtemp, spo2, hrv, daytimeRHR: [Double?]
    }
    enum Column: Decodable {
        case numbers([Double?]), strings([String]), bools([Bool?])
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode([Double?].self) { self = .numbers(v); return }
            if let v = try? c.decode([Bool?].self) { self = .bools(v); return }
            self = .strings(try c.decode([String].self))
        }
        var numbers: [Double?] { if case let .numbers(v) = self { return v }; return [] }
        var strings: [String] { if case let .strings(v) = self { return v }; return [] }
        var bools: [Bool?] { if case let .bools(v) = self { return v }; return [] }
    }

    func assertClose(_ a: Double?, _ b: Double?, _ what: String) {
        switch (a, b) {
        case (nil, nil): return
        case let (x?, y?): XCTAssertEqual(x, y, accuracy: 1e-9 * max(1, abs(y)), what)
        default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))")
        }
    }

    func testMatchesPythonReference() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "monitor", withExtension: "json", subdirectory: "Fixtures"))
        let cases = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
        XCTAssertEqual(cases.count, 2)
        let keys: [(Monitor.Vital, String)] = [(.sleepHR, "sleep_hr"), (.resp, "resp"), (.wtemp, "wtemp"),
                                               (.spo2, "spo2"), (.hrv, "hrv"), (.dayRHR, "day_rhr")]
        for c in cases {
            let inp = c.input, e = c.expected
            let series: [Monitor.Vital: [Double?]] = [.sleepHR: inp.sleepHR, .resp: inp.resp, .wtemp: inp.wtemp,
                                                      .spo2: inp.spo2, .hrv: inp.hrv, .dayRHR: inp.daytimeRHR]
            let days = Monitor.days(series, count: inp.sleepHR.count, earliest: inp.earliest)
            let vitals = e["vitals"]!.numbers, out = e["out"]!.numbers, flag = e["flag"]!.bools, state = e["state"]!.strings
            XCTAssertGreaterThan(days.filter { $0.flag != nil }.count, 100, c.name)
            for (i, d) in days.enumerated() {
                let at = "\(c.name) day \(i)"
                for (v, k) in keys {
                    assertClose(d.z[v], e["z_" + k]!.numbers[i], "\(at) z \(k)")
                    assertClose(d.drift[v], e["drift_" + k]!.numbers[i], "\(at) drift \(k)")
                }
                XCTAssertEqual(Double(d.vitals), vitals[i], "\(at) vitals")
                XCTAssertEqual(d.outCount.map(Double.init), out[i], "\(at) out")
                XCTAssertEqual(d.flag, flag[i], "\(at) flag")
                XCTAssertEqual(d.status.rawValue, state[i], "\(at) status")
            }
        }
    }
}
