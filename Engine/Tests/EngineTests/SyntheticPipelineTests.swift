import XCTest
@testable import Engine
import SyntheticHealth

/// The engine on the Swift synthetic person: what it finds against what the generator meant.
final class SyntheticPipelineTests: XCTestCase {
    static let person = SyntheticHealth(days: 120, seed: 2)
    static let pipeline = Pipeline(person.raw, age: 30, female: false)

    func testSameSeedSameStreams() {
        let a = SyntheticHealth(days: 15, seed: 5), b = SyntheticHealth(days: 15, seed: 5), c = SyntheticHealth(days: 15, seed: 6)
        XCTAssertEqual(a.raw.heartRate.map(\.bpm), b.raw.heartRate.map(\.bpm))
        XCTAssertEqual(a.raw.sleep.map(\.start), b.raw.sleep.map(\.start))
        XCTAssertNotEqual(a.raw.heartRate.map(\.bpm), c.raw.heartRate.map(\.bpm))
    }

    func testStreamsAreSorted() {
        let r = Self.person.raw
        XCTAssertEqual(r.heartRate.map(\.time), r.heartRate.map(\.time).sorted())
        XCTAssertEqual(r.hrv.map(\.start), r.hrv.map(\.start).sorted())
        XCTAssertEqual(r.dailySteps.count, r.days)
    }

    func testNightsMatchWhatWasMeant() {
        let p = Self.pipeline, truth = Self.person.truth
        var found = 0
        for d in 0..<truth.count {
            guard let e = p.nights.main[d], let onset = truth[d].onset else { continue }
            found += 1
            XCTAssertEqual(e.onset, onset, "day \(d) onset")
            XCTAssertLessThanOrEqual(e.tst, truth[d].minutesAsleep! + 1, "day \(d)")
            XCTAssertGreaterThan(e.tst, truth[d].minutesAsleep! - 45, "day \(d)")
        }
        XCTAssertGreaterThanOrEqual(found, truth.count - 1)
    }

    func testRecoveryIsCenteredAndSeesIllness() {
        let p = Self.pipeline
        let usual = (30..<120).filter { !(60...62).contains($0) }.compactMap { p.recovery[$0].composite }
        XCTAssertGreaterThan(usual.count, 80)
        let mean = usual.reduce(0, +) / Double(usual.count)
        let sd = (usual.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(usual.count - 1)).squareRoot()
        XCTAssertEqual(mean, 0, accuracy: 0.4, "positions are relative to the person's own range")
        XCTAssertGreaterThan(sd, 0.5)
        XCTAssertLessThan(sd, 1.6)
        for d in 60...62 { XCTAssertLessThan(p.recovery[d].composite!, -1.5, "illness day \(d)") }
        XCTAssertTrue((60...62).allSatisfy { p.monitor[$0].flag == true }, "two or more vitals out of range")
        XCTAssertLessThan((30..<120).filter { !(60...64).contains($0) && p.monitor[$0].flag == true }.count, 6, "few false flags")
    }

    func testSleepLoadDaytimeAndHealthspanReachTheirStates() {
        let p = Self.pipeline
        XCTAssertGreaterThan(p.sleep[30...].filter { $0.status == .full }.count, 85)
        XCTAssertGreaterThan(p.daytime.load[60...].filter { $0.status == .full }.count, 55)
        XCTAssertEqual(p.daytime.stillKind, .flagAndSteps)
        XCTAssertGreaterThan(p.daytime.status[40...].filter { $0 == .full }.count, 70)
        let h = p.healthspan(on: 119)
        XCTAssertEqual(h.assessment.state, .early)
        XCTAssertTrue(h.assessment.missing.isEmpty)
        XCTAssertNotNil(h.assessment.value)
    }

    func testLimitedHistoryShortensBaselines() {
        // The person allowed history only from day 40: baselines start there (14 nights to be ready).
        let p = Pipeline(Self.person.raw, age: 30, female: false, earliest: 40)
        XCTAssertTrue((0..<54).allSatisfy { p.recovery[$0].status == .calibrating })
        XCTAssertGreaterThan((54..<120).filter { p.recovery[$0].status == .full }.count, 55)
    }

    func testDefectsShowUpAsDataStates() {
        func run(_ defects: SyntheticHealth.Defects, days: Int = 60) -> (SyntheticHealth, Pipeline) {
            let s = SyntheticHealth(days: days, seed: 4, defects: defects)
            return (s, Pipeline(s.raw, age: 30, female: false))
        }
        let (two, p2) = run([.twoSources])
        XCTAssertGreaterThanOrEqual(p2.nights.main.compactMap { $0 }.filter { $0.source == 1 }.count, two.truth.count - 1, "the staged source wins")
        XCTAssertEqual(run([.noFlag]).1.daytime.stillKind, .stepsProxy)
        XCTAssertEqual(run([.noFlag, .noSteps]).1.daytime.stillKind, .none)
        let (clock, pc) = run([.clockChange])
        XCTAssertGreaterThanOrEqual(pc.nights.main.compactMap { $0 }.count, clock.truth.count - 2, "nights survive the clock change")
        let ps = run([.noSleep]).1
        XCTAssertTrue(ps.sleep.allSatisfy { $0.status == .noData })
        XCTAssertGreaterThan(ps.daytime.dayRHR.compactMap { $0 }.count, 50, "waking day falls back to 07:00-22:00")
        let ph = run([.noHRV]).1
        XCTAssertTrue(ph.recovery[20...].allSatisfy { $0.status == .partial || $0.status == .calibrating })
        let pu = run([.unstagedShort]).1
        XCTAssertGreaterThan(pu.nights.main.compactMap { $0 }.count, 55, "short unstaged blocks are chained into nights")
    }
}
