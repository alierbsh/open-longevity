import XCTest
@testable import Engine
import SyntheticHealth

final class LiftLogTests: XCTestCase {
    static let day = 1_796_601_600    // 7 December 2026, a Monday

    /// Bench 3 × 5–8 over five sessions and overhead press beside it, as "Push"; rows as "Pull" between them.
    static func log() -> (LiftLog, bench: LiftLog.Lift, press: LiftLog.Lift, row: LiftLog.Lift) {
        var log = LiftLog()
        let bench = log.lift(named: "Bench press", low: 5, high: 8, sets: 3)
        let press = log.lift(named: "Overhead press", low: 5, high: 8, sets: 3)
        let row = log.lift(named: "Seated row", low: 8, high: 12, sets: 3, step: 5)
        let push: [(Double, [Int])] = [(57.5, [8, 8, 7]), (57.5, [8, 8, 8]), (60, [6, 6, 5]), (60, [7, 6, 6]), (60, [7, 7, 6])]
        for (k, s) in push.enumerated() {
            log.save(.init(id: log.nextSessionID, time: day + (k * 3 - 12) * 86_400 + 18 * 3600, name: "Push",
                           entries: [.init(lift: bench.id, weight: s.0, reps: s.1), .init(lift: press.id, weight: 35, reps: [8, 7, 7])]))
            log.save(.init(id: log.nextSessionID, time: day + (k * 3 - 11) * 86_400 + 18 * 3600, name: "Pull",
                           entries: [.init(lift: row.id, weight: 50, reps: [10, 9, 9])]))
        }
        return (log, bench, press, row)
    }

    func testDoubleProgression() throws {
        let (log, bench, _, row) = Self.log()
        // In the range: the same weight, last time's reps.
        let plan = try XCTUnwrap(log.plan(for: bench))
        XCTAssertEqual(plan.weight, 60)
        XCTAssertEqual(plan.reps, [7, 7, 6])
        XCTAssertFalse(plan.raised)
        XCTAssertEqual(LiftLog.toTop(bench, try XCTUnwrap(log.last(of: bench.id)).entry), 4)
        // Every set at the top: a step up, from the bottom of the range.
        let after = try XCTUnwrap(log.plan(for: bench, before: Self.day - 6 * 86_400))
        XCTAssertEqual(after.weight, 60)
        XCTAssertEqual(after.reps, [5, 5, 5])
        XCTAssertTrue(after.raised)
        XCTAssertTrue(LiftLog.atTop(bench, .init(lift: bench.id, weight: 57.5, reps: [8, 8, 8])))
        XCTAssertFalse(LiftLog.atTop(bench, .init(lift: bench.id, weight: 57.5, reps: [8, 8])))
        XCTAssertFalse(LiftLog.atTop(bench, .init(lift: bench.id, weight: 57.5, reps: [8, 8, 7])))
        XCTAssertEqual(LiftLog.toTop(bench, .init(lift: bench.id, weight: 60, reps: [9, 8])), 8)
        // A lift's own step.
        var top = log
        top.save(.init(id: top.nextSessionID, time: Self.day + 4 * 86_400, name: "Pull", entries: [.init(lift: row.id, weight: 50, reps: [12, 12, 13])]))
        XCTAssertEqual(top.plan(for: row)?.weight, 55)
        // Never written: nothing to open with.
        var fresh = log
        let curl = fresh.lift(named: "Leg curl", low: 10, high: 15, sets: 3)
        XCTAssertNil(fresh.plan(for: curl))
    }

    func testDaysShareTheirLiftsAndRotate() {
        var (log, bench, press, row) = Self.log()
        XCTAssertEqual(log.template("push").map(\.id), [bench.id, press.id])
        XCTAssertEqual(log.template(" Pull ").map(\.id), [row.id])
        XCTAssertEqual(log.template("Legs"), [])
        // Pull was written last: Push comes next.
        XCTAssertEqual(log.rotation(now: Self.day + 2 * 86_400), ["Push", "Pull"])
        log.save(.init(id: log.nextSessionID, time: Self.day + 2 * 86_400, name: "Push", entries: [.init(lift: bench.id, weight: 60, reps: [])]))
        XCTAssertEqual(log.rotation(now: Self.day + 3 * 86_400), ["Pull", "Push"])
        // A lift left unwritten stays in its day and out of its own history.
        XCTAssertEqual(log.template("Push").map(\.id), [bench.id])
        XCTAssertEqual(log.last(of: bench.id)?.entry.reps, [7, 7, 6])
        // A day not written for six weeks is out of the rotation.
        XCTAssertEqual(log.rotation(now: Self.day + 60 * 86_400), [])
        // The same name again: the same lift, with its new range.
        let again = log.lift(named: "bench press ", low: 6, high: 10, sets: 4)
        XCTAssertEqual(again.id, bench.id)
        XCTAssertEqual(log.lifts.count, 3)
        XCTAssertEqual(log.lift(bench.id)?.high, 10)
    }

    func testSessionsJoinTheDaysWorkouts() {
        let (log, _, _, _) = Self.log()
        let t = Self.day + 18 * 3600
        func w(_ activity: String, _ start: Int, _ minutes: Int) -> RawData.WorkoutRecord {
            .init(activity: activity, start: start, end: start + minutes * 60, minutes: Double(minutes), hrAvg: 100, hrMax: 140, zones: nil)
        }
        // The newest Push was written at 18:00 on the Monday; a walk that morning, strength 17:30–18:30, a late run.
        let workouts = [w("Walking", Self.day + 9 * 3600, 40), w("TraditionalStrengthTraining", t - 1800, 60), w("Running", t + 2 * 3600, 30),
                        w("TraditionalStrengthTraining", Self.day - 86_400 + 18 * 3600, 60)]
        let links = log.links(workouts)
        let push = log.sessions.last { $0.name == "Push" }!
        XCTAssertEqual(links[push.id], 1)
        // The Pull of the day after has no workout on its day.
        let pull = log.sessions.last { $0.name == "Pull" }!
        XCTAssertNil(links[pull.id])
        // Without a strength workout the nearest one of the day takes it; a workout takes one session only.
        let walkOnly = log.links([w("Walking", t + 1800, 40)])
        XCTAssertEqual(walkOnly[push.id], 0)
        XCTAssertEqual(walkOnly.count, 1)
    }

    func testDraft() throws {
        let (log, bench, press, row) = Self.log()
        var draft = LogDraft(new: "Push", log: log, now: Self.day + 3 * 86_400)
        XCTAssertEqual(draft.items.map(\.lift.id), [bench.id, press.id])
        XCTAssertEqual(draft.items[0].weight, 60)
        XCTAssertEqual(draft.items[0].hints, [7, 7, 6])
        XCTAssertEqual(draft.items[0].reps, [nil, nil, nil])
        XCTAssertEqual(draft.items[0].last?.reps, [7, 7, 6])
        XCTAssertEqual(draft.lastTime, Self.day + 18 * 3600)
        XCTAssertFalse(draft.hasReps)
        draft.items[0].write(8)
        draft.items[0].write(7)
        XCTAssertEqual(draft.items[0].active, 2)
        draft.items[0].reopen(0)
        XCTAssertEqual(draft.items[0].active, 0)
        draft.items[0].write(7)
        draft.items[0].write(7)
        XCTAssertNil(draft.items[0].active)
        draft.items[0].write(9)
        XCTAssertEqual(draft.items[0].written, [7, 7, 7])
        draft.items[0].step(1)
        XCTAssertEqual(draft.items[0].weight, 62.5)
        draft.items[0].step(-1)
        draft.add(row, log: log)
        draft.add(row, log: log)
        XCTAssertEqual(draft.items.count, 3)
        XCTAssertEqual(draft.items[2].weight, 50)
        draft.remove(row.id)
        XCTAssertTrue(draft.hasReps)
        var next = log
        next.save(draft.session)
        XCTAssertEqual(next.sessions.count, log.sessions.count + 1)
        XCTAssertEqual(next.last(of: bench.id)?.entry.reps, [7, 7, 7])
        // The press was in the day but not written: still in the day, not in its history.
        XCTAssertEqual(next.template("Push").map(\.id), [bench.id, press.id])
        XCTAssertEqual(next.history(of: press.id).count, 5)
        // Opened again to change: what was written is there, and saving replaces it.
        var edit = LogDraft(editing: try XCTUnwrap(next.sessions.last), log: next)
        XCTAssertFalse(edit.isNew)
        XCTAssertEqual(edit.items[0].reps, [7, 7, 7])
        XCTAssertEqual(edit.items[0].hints, [7, 7, 6])
        XCTAssertEqual(edit.items[1].reps, [nil, nil, nil])
        edit.items[0].reopen(2)
        edit.items[0].write(8)
        next.save(edit.session)
        XCTAssertEqual(next.sessions.count, log.sessions.count + 1)
        XCTAssertEqual(next.last(of: bench.id)?.entry.reps, [7, 7, 8])
        next.remove(session: edit.id)
        XCTAssertEqual(next, log)
        // A day that is new: no lifts yet, and a weight that never goes under zero.
        var first = LogDraft(new: "Legs", log: log, now: Self.day)
        XCTAssertTrue(first.items.isEmpty)
        XCTAssertNil(first.lastTime)
        var mutable = log
        first.add(mutable.lift(named: "Squat", low: 6, high: 10, sets: 4), log: mutable)
        XCTAssertEqual(first.items[0].weight, 0)
        XCTAssertEqual(first.items[0].hints, [6, 6, 6, 6])
        first.items[0].step(-1)
        XCTAssertEqual(first.items[0].weight, 0)
    }

    func testFile() throws {
        let (log, _, _, _) = Self.log()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-lifts.json")
        defer { try? FileManager.default.removeItem(at: url) }
        try log.save(to: url)
        XCTAssertEqual(try LiftLog.load(from: url), log)
        // A file edited by hand: senseless values go, the rest stays, nothing stops the app.
        let hostile = """
        {"version":9,"lifts":[{"id":1,"name":"Bench","low":8,"high":5,"sets":0,"step":-1},{"id":1,"name":"Twice","low":1,"high":2,"sets":1,"step":1},
        {"id":2,"name":"  ","low":1,"high":2,"sets":1,"step":1}],
        "sessions":[{"id":3,"time":20,"name":"B","entries":[{"lift":1,"weight":1e9,"reps":[-4,100000]},{"lift":7,"weight":5,"reps":[5]}]},
        {"id":4,"time":10,"name":"A","entries":[]},{"id":4,"time":11,"name":"Again","entries":[]}]}
        """
        try Data(hostile.utf8).write(to: url)
        let read = try LiftLog.load(from: url)
        XCTAssertEqual(read.lifts, [.init(id: 1, name: "Bench", low: 5, high: 8, sets: 1, step: 2.5)])
        XCTAssertEqual(read.sessions.map(\.id), [4, 3])
        XCTAssertEqual(read.sessions[1].entries, [.init(lift: 1, weight: 1000, reps: [0, 200])])
        XCTAssertNotNil(read.plan(for: read.lifts[0]))
        XCTAssertThrowsError(try LiftLog.load(from: url.appendingPathExtension("missing")))
        try Data("{".utf8).write(to: url)
        XCTAssertThrowsError(try LiftLog.load(from: url))
    }

    func testSampleLog() throws {
        let person = SyntheticHealth(days: 200, seed: 7)
        let log = LiftLog.sample(workouts: person.raw.workouts, days: ["İtiş", "Çekiş", "Bacak"])
        XCTAssertEqual(log.lifts.count, 6)
        XCTAssertGreaterThan(log.sessions.count, 20)
        XCTAssertEqual(Set(log.sessions.map(\.name)), ["İtiş", "Çekiş", "Bacak"])
        XCTAssertEqual(log.repaired, log)
        // Every session sits inside a strength workout, and the bench has gone up at least once.
        XCTAssertEqual(log.links(person.raw.workouts).count, log.sessions.count)
        let bench = try XCTUnwrap(log.lifts.first { $0.name == "Bench press" })
        XCTAssertGreaterThan(Set(log.history(of: bench.id).map(\.entry.weight)).count, 1)
        XCTAssertTrue(log.history(of: bench.id).allSatisfy { $0.entry.reps.allSatisfy { (5...8).contains($0) } })
        XCTAssertEqual(LiftLog.sample(workouts: []).sessions, [])
    }
}
