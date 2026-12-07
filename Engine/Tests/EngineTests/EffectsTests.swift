import XCTest
@testable import Engine
import SyntheticHealth

final class EffectsTests: XCTestCase {
    struct Fixture: Decodable {
        struct Input: Decodable {
            let firstDay, days: Int
            let recovery, zSleepHR, zHRV, sleepMinutes, onsetMinutes, load, steps: [Double?]
            let onset, lastWorkoutEnd: [Int?]
            let workoutDay: [Bool]
        }
        struct Test: Decodable {
            let outcome, habit: String
            let yes, no, rows: Int
            let naive, adjusted, half1, half2: Double?
        }
        struct Expected: Decodable { let exposures: [String: [Double?]]; let tests: [Test] }
        struct Case: Decodable { let name: String; let input: Input; let expected: Expected }
        struct BH: Decodable { let p, q: [Double] }
        let bh: BH
        let cases: [Case]
    }

    static let habitKeys: [String: Effects.Habit] = ["workout": .workout, "hard_day": .hardDay, "late_workout": .lateWorkout,
        "late_bed": .lateBed, "short_prev_night": .shortPreviousNight, "many_steps": .manySteps, "weekend_night": .weekend]
    static let outcomeKeys: [String: Effects.Outcome] = ["recovery": .recovery, "sleep_hr_z": .sleepHR, "hrv_z": .hrv, "sleep_min": .sleepMinutes]

    func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "trends", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    func testBenjaminiHochberg() throws {
        let f = try fixture()
        for (a, b) in zip(Effects.benjaminiHochberg(f.bh.p), f.bh.q) { XCTAssertEqual(a, b, accuracy: 1e-12) }
    }

    /// Exposures, the naive difference, the adjusted model and the halves against the Python reference.
    func testParity() throws {
        for c in try fixture().cases {
            let i = c.input
            let inputs = Effects.Inputs(firstDay: i.firstDay, recovery: i.recovery, sleepHRZ: i.zSleepHR, hrvZ: i.zHRV,
                                        sleepMinutes: i.sleepMinutes, onset: i.onset, onsetMinutes: i.onsetMinutes, load: i.load,
                                        steps: i.steps, workoutDay: i.workoutDay, lastWorkoutEnd: i.lastWorkoutEnd)
            let x = Effects.exposures(inputs, window: 0..<i.days)
            for (key, values) in c.expected.exposures {
                XCTAssertEqual(x[Self.habitKeys[key]!], values, "\(c.name) \(key)")
            }
            let results = Effects.compute(inputs, end: i.days - 1, shifts: 0)
            XCTAssertEqual(results.count, c.expected.tests.count, c.name)
            for (r, t) in zip(results, c.expected.tests) {
                let at = "\(c.name) \(t.outcome) \(t.habit)"
                XCTAssertEqual(r.outcome, Self.outcomeKeys[t.outcome], at)
                XCTAssertEqual(r.habit, Self.habitKeys[t.habit], at)
                XCTAssertEqual(r.yes, t.yes, at)
                XCTAssertEqual(r.no, t.no, at)
                XCTAssertEqual(r.modelNights, t.rows, at)
                assertClose(r.naive, t.naive, "\(at) naive")
                assertClose(r.adjusted, t.adjusted, "\(at) adjusted", tolerance: 1e-8)
                assertClose(r.firstHalf, t.half1, "\(at) half 1")
                assertClose(r.secondHalf, t.half2, "\(at) half 2")
            }
        }
    }

    static func results(hardDayNightHR: Double, seed: UInt64) -> [Effects.Result] {
        var person = SyntheticHealth.Person()
        person.hardDayNightHR = hardDayNightHR
        person.regularWeek = false
        let s = SyntheticHealth(days: 365, seed: seed, person: person)
        let p = Pipeline(s.raw, age: 30, female: false)
        return Effects.compute(Effects.Inputs(p, workouts: s.raw.workouts, firstDay: s.raw.firstDay), end: 364, shifts: 200)
    }

    /// The synthetic person's night heart rate is 1.5 bpm higher after a run: the filter must find it,
    /// in the right direction, under "hard day". Workouts fall on random days here: a habit kept on
    /// the same weekday every week cannot be told apart from the weekday (the circular shifts realign
    /// it every 7 days, so p never drops below about 1/7), and the filter rightly stays silent.
    func testFindsTheBuiltInEffect() throws {
        let r = Self.results(hardDayNightHR: 1.5, seed: 31)
        let hard = try XCTUnwrap(r.first { $0.outcome == .sleepHR && $0.habit == .hardDay })
        XCTAssertTrue(hard.shown, "p \(String(describing: hard.p)) q \(String(describing: hard.q))")
        XCTAssertLessThan(hard.adjusted!, 0, "a higher night heart rate is worse")
    }

    /// Without the effect nothing should pass the filter (false findings stay rare).
    func testShowsNothingWhereThereIsNothing() {
        let shown = [41, 42].flatMap { Self.results(hardDayNightHR: 0, seed: UInt64($0)).filter(\.shown) }
        XCTAssertLessThanOrEqual(shown.count, 1, shown.map { "\($0.outcome) \($0.habit)" }.joined(separator: ", "))
    }

    func testAWeeklyHabitCannotBeToldApartFromTheWeekday() throws {
        var person = SyntheticHealth.Person()
        person.regularWeek = true
        let s = SyntheticHealth(days: 365, seed: 31, person: person)
        let p = Pipeline(s.raw, age: 30, female: false)
        let r = Effects.compute(Effects.Inputs(p, workouts: s.raw.workouts, firstDay: s.raw.firstDay), end: 364, shifts: 200)
        let hard = try XCTUnwrap(r.first { $0.outcome == .sleepHR && $0.habit == .hardDay })
        XCTAssertFalse(hard.shown)
        XCTAssertGreaterThan(hard.p!, 0.1)
    }
}
