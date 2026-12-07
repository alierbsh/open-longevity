import XCTest
@testable import Engine

final class BaselineTests: XCTestCase {
    func testPlainMeanAndSDBelowTenValues() {
        let r = Baseline.centerSpread([1, 2, 3, 4] as [Double])
        XCTAssertEqual(r.center!, 2.5, accuracy: 1e-12)
        XCTAssertEqual(r.spread!, 1.2909944487358056, accuracy: 1e-12)
        XCTAssertEqual(r.n, 4)
    }

    func testWinsorisedFromTenValues() {
        let r = Baseline.centerSpread((1...10).map(Double.init))
        XCTAssertEqual(r.center!, 5.5, accuracy: 1e-12)
        XCTAssertEqual(r.spread!, 1.5596 * (46.66 / 9).squareRoot(), accuracy: 1e-9)
    }

    func testStatesFollowTheCount() {
        let series: [Double?] = (0..<20).map { Double($0 % 3) }
        let b = Baseline.rolling(series, spec: .init(window: 28))
        XCTAssertEqual(b[0].state, .noBaseline)
        XCTAssertEqual(b[5].state, .calibrating)
        XCTAssertEqual(b[13].state, .calibrating)
        XCTAssertEqual(b[14].state, .ready)
        XCTAssertEqual(b[14].n, 14)
    }

    func testEarliestCutsHistory() {
        let series: [Double?] = (0..<40).map { Double($0) }
        let b = Baseline.rolling(series, spec: .init(window: 28), earliest: 30)
        XCTAssertEqual(b[35].n, 5)
        XCTAssertEqual(b[29].n, 0)
    }
}
