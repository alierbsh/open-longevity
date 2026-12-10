import Foundation
import XCTest
@testable import Engine

final class BeatSeriesTests: XCTestCase {
    /// 61 beats whose intervals wander around a second; a missed beat before beats 18 and 42 (the interval doubles
    /// and the device flags a gap) and a double-counted beat (a 250 ms interval).
    static func series() -> [BeatSeries.Beat] {
        let truth: [Double] = (0..<60).map { i -> Double in
            let x = Double(i)
            let wave: Double = 45 * sin(0.7 * x) + 20 * cos(1.9 * x)
            return 1000 + wave
        }
        var rr = truth
        for g in [17, 41] { rr[g] = truth[g] + truth[g + 1] }
        rr[29] = 250
        var t = 0.0, beats = [BeatSeries.Beat(time: 0, precededByGap: false)]
        for (i, r) in rr.enumerated() {
            t += r / 1000
            beats.append(.init(time: t, precededByGap: i == 17 || i == 41))
        }
        return beats
    }

    /// The reference's rule on the same series, written as the export writes it (the instantaneous rate next
    /// to each beat), gives these numbers; the device's gap flag must give the same.
    func testSameAsTheReference() throws {
        let m = BeatSeries.measure(Self.series())
        XCTAssertEqual(m.differences, 53)
        XCTAssertEqual(try XCTUnwrap(m.rmssd), 31.33809048951775, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.meanRR), 1002.0874499118994, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.gapShare), 0.05, accuracy: 1e-12)
    }

    /// Without the flag a doubled interval inside 300-2000 ms would pass; the flag alone keeps it out.
    func testTheGapFlagDoesTheWork() throws {
        let truth: [Double] = (0..<30).map { i -> Double in 700 + 30 * sin(Double(i)) }
        var t = 0.0, flagged = [BeatSeries.Beat(time: 0, precededByGap: false)], unflagged = flagged
        for (i, r) in truth.enumerated() {
            let interval = i == 12 ? r + truth[i + 1] : r
            t += interval / 1000
            flagged.append(.init(time: t, precededByGap: i == 12))
            unflagged.append(.init(time: t, precededByGap: false))
        }
        let with = BeatSeries.measure(flagged), without = BeatSeries.measure(unflagged)
        XCTAssertEqual(with.differences, without.differences - 2)
        XCTAssertLessThan(try XCTUnwrap(with.rmssd), 50)
        XCTAssertGreaterThan(try XCTUnwrap(without.rmssd), 150)
    }

    func testTooFewDifferences() {
        let beats = (0...10).map { BeatSeries.Beat(time: Double($0), precededByGap: false) }
        let m = BeatSeries.measure(beats)
        XCTAssertNil(m.rmssd)
        XCTAssertEqual(m.meanRR, 1000)
        XCTAssertEqual(m.differences, 9)
        XCTAssertNil(BeatSeries.measure([]).rmssd)
    }

    func testWindow() throws {
        let w = BeatSeries.window(start: 100, end: 160, sdnn: 48, beats: Self.series())
        XCTAssertEqual(try XCTUnwrap(w.lnRMSSD), log(31.33809048951775), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(w.hr), 60_000 / 1002.0874499118994, accuracy: 1e-9)
        XCTAssertEqual(w.sdnn, 48)
        XCTAssertEqual([w.start, w.end], [100, 160])
    }
}
