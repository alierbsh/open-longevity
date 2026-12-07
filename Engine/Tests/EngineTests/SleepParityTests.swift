import Foundation
import XCTest
@testable import Engine

/// Compares Sleep with the Python reference on synthetic nights (Fixtures/sleep.json).
final class SleepParityTests: XCTestCase {
    struct File: Decodable { let cases: [Case] }
    struct Case: Decodable {
        let name: String
        let input: Input
        let expected: Expected
    }
    struct Input: Decodable {
        let firstDay: Int
        let boundaryHour: Double
        let onset, wake: [Int?]
        let tst, tst24, awake, span: [Double?]
        let extra: [[Int]]
    }
    struct Expected: Decodable {
        let typical, target, mean7, balanceTypical, balanceFloor, sri14, onsetSD14, continuityZ, bedLo, bedHi: [Double?]
        let typicalN, sriPairs: [Int]
        let typicalState, state: [String]
        let broken: [Bool?]
    }

    func assertClose(_ a: Double?, _ b: Double?, _ what: String) {
        switch (a, b) {
        case (nil, nil): return
        case let (x?, y?): XCTAssertEqual(x, y, accuracy: 1e-9 * max(1, abs(y)), what)
        default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))")
        }
    }

    func testMatchesPythonReference() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "sleep", withExtension: "json", subdirectory: "Fixtures"))
        let cases = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
        XCTAssertEqual(cases.count, 2)
        for c in cases {
            let inp = c.input
            let nights = inp.tst.indices.map { i in
                Sleep.Night(onset: inp.onset[i], wake: inp.wake[i], tst: inp.tst[i], tst24: inp.tst24[i],
                            awake: inp.awake[i], span: inp.span[i])
            }
            let extra = inp.extra.map { Sleep.Episode(onset: $0[0], wake: $0[1]) }
            let days = Sleep.days(nights, firstDay: inp.firstDay, boundaryHour: inp.boundaryHour, extra: extra)
            let e = c.expected
            XCTAssertGreaterThan(days.compactMap(\.sri14).count, 100, c.name)
            for (i, d) in days.enumerated() {
                let at = "\(c.name) day \(i)"
                assertClose(d.typical, e.typical[i], "\(at) typical")
                XCTAssertEqual(d.typicalN, e.typicalN[i], "\(at) typicalN")
                XCTAssertEqual(d.typicalState.rawValue, e.typicalState[i], "\(at) typicalState")
                assertClose(d.target, e.target[i], "\(at) target")
                assertClose(d.mean7, e.mean7[i], "\(at) mean7")
                assertClose(d.balanceTypical, e.balanceTypical[i], "\(at) balanceTypical")
                assertClose(d.balanceFloor, e.balanceFloor[i], "\(at) balanceFloor")
                assertClose(d.sri14, e.sri14[i], "\(at) sri14")
                XCTAssertEqual(d.sriPairs, e.sriPairs[i], "\(at) sriPairs")
                assertClose(d.onsetSD14, e.onsetSD14[i], "\(at) onsetSD14")
                assertClose(d.continuityZ, e.continuityZ[i], "\(at) continuityZ")
                XCTAssertEqual(d.broken, e.broken[i], "\(at) broken")
                assertClose(d.bedtimeFrom, e.bedLo[i], "\(at) bedtimeFrom")
                assertClose(d.bedtimeTo, e.bedHi[i], "\(at) bedtimeTo")
                XCTAssertEqual(d.status.rawValue, e.state[i], "\(at) status")
            }
        }
    }
}
