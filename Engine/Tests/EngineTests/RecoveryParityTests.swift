import Foundation
import XCTest
@testable import Engine

/// Compares the Swift engine with expected values computed by the Python reference on
/// synthetic nights (Fixtures/recovery.json).
final class RecoveryParityTests: XCTestCase {
    struct File: Decodable { let cases: [Case] }
    struct Case: Decodable {
        let name: String
        let earliest: Int?
        let input: Input
        let expected: Expected
    }
    struct Input: Decodable {
        let hrTrim, resp, wtemp, lnRMSSD: [Double?]
        let hrvWindows: [Int]
    }
    struct Expected: Decodable {
        let composite: [Double?]
        let inputs: [Int]
        let level: [Int?]
        let state: [String]
        let hrv: [Double?]
        let hrvK: [Double?]
        let hrvSpan: [Int]
        let z_sleepHR, z_resp, z_wtemp, z_hrv: [Double?]
        let state_sleepHR, state_resp, state_wtemp, state_hrv: [String]
        let n_sleepHR, n_resp, n_wtemp, n_hrv: [Int]
    }

    func load() throws -> [Case] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "recovery", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
    }

    func assertClose(_ a: Double?, _ b: Double?, _ what: String, tolerance: Double = 1e-9) {
        switch (a, b) {
        case (nil, nil): return
        case let (x?, y?): XCTAssertEqual(x, y, accuracy: tolerance * max(1, abs(y)), what)
        default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))")
        }
    }

    func testMatchesPythonReference() throws {
        let cases = try load()
        XCTAssertEqual(cases.count, 3)
        for c in cases {
            let nights = c.input.hrTrim.indices.map { i in
                Recovery.Night(sleepHR: c.input.hrTrim[i], resp: c.input.resp[i], wtemp: c.input.wtemp[i],
                               lnRMSSD: c.input.lnRMSSD[i], hrvWindows: c.input.hrvWindows[i])
            }
            let days = Recovery.days(nights, earliest: c.earliest)
            let e = c.expected
            XCTAssertEqual(days.count, e.composite.count, c.name)
            XCTAssertGreaterThan(days.compactMap(\.composite).count, 60, "\(c.name): too few composites to be a real check")
            let z: [(Recovery.Input, [Double?], [String], [Int])] = [
                (.sleepHR, e.z_sleepHR, e.state_sleepHR, e.n_sleepHR), (.resp, e.z_resp, e.state_resp, e.n_resp),
                (.wtemp, e.z_wtemp, e.state_wtemp, e.n_wtemp), (.hrv, e.z_hrv, e.state_hrv, e.n_hrv)
            ]
            for (i, d) in days.enumerated() {
                let at = "\(c.name) day \(i)"
                assertClose(d.composite, e.composite[i], "\(at) composite")
                XCTAssertEqual(d.inputs, e.inputs[i], "\(at) inputs")
                XCTAssertEqual(d.level, e.level[i], "\(at) level")
                XCTAssertEqual(d.status.rawValue, e.state[i], "\(at) status")
                assertClose(d.hrv.value, e.hrv[i], "\(at) pooled hrv")
                assertClose(d.hrv.windows, e.hrvK[i], "\(at) hrv windows")
                XCTAssertEqual(d.hrv.nights, e.hrvSpan[i], "\(at) hrv span")
                for (input, zs, states, ns) in z {
                    assertClose(d.z[input], zs[i], "\(at) z \(input)")
                    XCTAssertEqual(d.state[input]?.rawValue, states[i], "\(at) state \(input)")
                    XCTAssertEqual(d.n[input], ns[i], "\(at) n \(input)")
                }
            }
        }
    }
}
