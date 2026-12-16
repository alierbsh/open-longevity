import XCTest
@testable import Engine
@testable import Presentation
import SyntheticHealth

final class TrainingTests: XCTestCase {
    static let day = 1_796_601_600    // 7 December 2026, a Monday

    /// Bench 3 × 5–8: two sessions at 57,5 kg up to the top, then three at 60 kg.
    static func log(last: [Int] = [7, 7, 6]) -> (LiftLog, LiftLog.Lift) {
        var log = LiftLog()
        let bench = log.lift(named: "Bench press", low: 5, high: 8, sets: 3)
        let push: [(Double, [Int])] = [(57.5, [8, 8, 7]), (57.5, [8, 8, 8]), (60, [6, 6, 5]), (60, [7, 6, 6]), (60, last)]
        for (k, s) in push.enumerated() {
            log.save(.init(id: log.nextSessionID, time: day + (k * 3 - 12) * 86_400 + 18 * 3600, name: "Push",
                           entries: [.init(lift: bench.id, weight: s.0, reps: s.1)]))
        }
        return (log, bench)
    }

    func testWeightsAndEntries() {
        XCTAssertEqual(LiftWords.weight(60, .tr), "60")
        XCTAssertEqual(LiftWords.weight(57.5, .tr), "57,5")
        XCTAssertEqual(LiftWords.weight(57.5, .en), "57.5")
        XCTAssertEqual(LiftWords.weight(61.25, .tr), "61,25")
        XCTAssertEqual(LiftWords.weight(.nan, .tr), "–")
        XCTAssertEqual(LiftWords.entry(.init(lift: 1, weight: 62.5, reps: [7, 7, 6]), .tr), "62,5 kg × 7 · 7 · 6")
        XCTAssertEqual(LiftWords.date(Self.day, .tr), "7 Aralık")
        XCTAssertEqual(LiftWords.date(Self.day, .en), "December 7")
        XCTAssertEqual(LiftWords.logDate(Self.day, last: Self.day - 5 * 86_400, .tr), "Pazartesi, 7 Aralık · geçen sefer 2 Aralık")
        XCTAssertEqual(LiftWords.logDate(Self.day, last: nil, .en), "Monday, December 7")
        XCTAssertEqual(LiftWords.ask(active: 1, .tr), "2. set: kaç tekrar?")
        XCTAssertEqual(LiftWords.ask(active: nil, .en), "Every set is written")
        XCTAssertEqual(LiftWords.hint(active: 0, last: 7, .tr), "geçen sefer 7")
        XCTAssertEqual(LiftWords.hint(active: nil, last: 7, .tr), "değiştirmek için sete dokun")
        XCTAssertEqual(Words.count(4, .tr), "dört")
        XCTAssertEqual(Words.count(1, .en), "one")
        XCTAssertEqual(Words.count(12, .tr), "12")
    }

    func testLiftPage() {
        let (log, bench) = Self.log()
        let tr = LiftPage(bench, log: log, todayStart: Self.day, .tr)
        XCTAssertEqual(tr.headline, "Tepeye dört tekrar kaldı")
        XCTAssertEqual(tr.sentence, "Bugün 60 kg’da 7 · 7 · 6. Her sette 8 tekrara varınca sıra 62,5 kg’da.")
        XCTAssertEqual(tr.facts.map(\.label), ["Aralık", "Bu ağırlıkta", "Önceki ağırlık"])
        XCTAssertEqual(tr.facts.map(\.value), ["3 set, 5–8 tekrar", "3 antrenman, 1 Aralık’tan beri", "57,5 kg × 8 · 8 · 8"])
        XCTAssertEqual(tr.past.first, .init(label: "7 Aralık", value: "60 kg × 7 · 7 · 6"))
        XCTAssertEqual(tr.past.count, 5)
        XCTAssertEqual(tr.runs.map(\.weight), ["57,5 kg", "60 kg"])
        XCTAssertEqual(tr.runs.map(\.values.count), [2, 3])
        XCTAssertEqual(tr.runs[1].values.last ?? 0, 20.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(tr.lensLabel, "7 · 7 · 6")
        XCTAssertEqual([tr.lowLabel, tr.highLabel], ["5 tekrar", "8 tekrar"])
        let en = LiftPage(bench, log: log, todayStart: Self.day, .en)
        XCTAssertEqual(en.headline, "Four reps to the top")
        XCTAssertEqual(en.sentence, "Today 7 · 7 · 6 at 60 kg. Once every set reaches 8, it is 62.5 kg.")
        XCTAssertEqual(en.facts.map(\.value), ["3 sets, 5–8 reps", "3 sessions, since December 1", "57.5 kg × 8 · 8 · 8"])
        // Looked at on a later day.
        let later = LiftPage(bench, log: log, todayStart: Self.day + 86_400, .tr)
        XCTAssertEqual(later.sentence, "Son sefer, 7 Aralık: 60 kg’da 7 · 7 · 6. Her sette 8 tekrara varınca sıra 62,5 kg’da.")
        XCTAssertEqual(LiftPage(bench, log: log, todayStart: Self.day + 86_400, .en).sentence,
                       "Last time, December 7: 7 · 7 · 6 at 60 kg. Once every set reaches 8, it is 62.5 kg.")
        // One rep short, then every set at the top.
        let (one, _) = Self.log(last: [8, 8, 7])
        XCTAssertEqual(LiftPage(bench, log: one, todayStart: Self.day, .tr).headline, "Tepeye bir tekrar kaldı")
        XCTAssertEqual(LiftPage(bench, log: one, todayStart: Self.day, .en).headline, "One rep to the top")
        let (top, _) = Self.log(last: [8, 8, 8])
        let done = LiftPage(bench, log: top, todayStart: Self.day, .tr)
        XCTAssertEqual(done.headline, "Sıra 62,5 kg’da")
        XCTAssertEqual(done.sentence, "Bugün 60 kg’da 8 · 8 · 8: her set tepede. Sıradaki antrenman 62,5 kg’da, 5 tekrardan başlar.")
        XCTAssertEqual(LiftPage(bench, log: top, todayStart: Self.day, .en).headline, "Next up: 62.5 kg")
        // A lift nothing was written for.
        var fresh = log
        let curl = fresh.lift(named: "Leg curl", low: 10, high: 15, sets: 1)
        let empty = LiftPage(curl, log: fresh, todayStart: Self.day, .en)
        XCTAssertEqual(empty.headline, "Not written yet")
        XCTAssertNil(empty.sentence)
        XCTAssertEqual(empty.facts.map(\.value), ["1 set, 10–15 reps"])
        XCTAssertTrue(empty.runs.isEmpty)
        // The list: only lifts that were written, the newest first.
        XCTAssertEqual(LiftList(fresh, .tr).rows, [.init(id: bench.id, name: "Bench press", last: "60 kg × 7 · 7 · 6", when: "7 Aralık")])
    }

    func testAdvice() {
        typealias A = TrainingPage.Advice
        func a(_ level: Int?, _ streak: Int, _ load: Int?) -> A { TrainingPage.advice(level: level, streak: streak, load: load) }
        XCTAssertEqual(a(nil, 0, 0), .none)
        XCTAssertEqual(a(0, 0, 0), .asPlanned)
        XCTAssertEqual(a(1, 0, nil), .asPlanned)
        XCTAssertEqual(a(0, 0, -1), .roomLeft)
        XCTAssertEqual(a(2, 0, 1), .heavyWeek)
        XCTAssertEqual(a(-1, 1, 1), .oneNight)
        XCTAssertEqual(a(-1, 2, 0), .twoNights)
        XCTAssertEqual(a(-1, 3, 0), .lowNotLoad)
        XCTAssertEqual(a(-1, 3, nil), .lowNotLoad)
        XCTAssertEqual(a(-1, 4, 1), .easy)
        XCTAssertEqual(a(-2, 1, 0), .feel)
        XCTAssertEqual(a(-2, 1, 1), .easy)
        XCTAssertNil(TrainingPage.sentence(.none, level: 0, streak: 0, .tr))
        XCTAssertEqual(TrainingPage.sentence(.asPlanned, level: 0, streak: 0, .tr), "İkisi de yerinde. Planladığın gibi.")
        XCTAssertEqual(TrainingPage.sentence(.oneNight, level: -1, streak: 1, .tr), "Tek gece böyle. Planını değiştirmek için tek başına sebep değil.")
        XCTAssertEqual(TrainingPage.sentence(.easy, level: -1, streak: 3, .tr),
                       "Üç gecedir alışılmışın altındasın ve haftan alışılmıştan ağır. Bugün hafif bir gün mantıklı.")
        XCTAssertEqual(TrainingPage.sentence(.easy, level: -2, streak: 1, .en),
                       "Last night was well below your usual, and your week is heavier than usual. A light day makes sense today.")
        XCTAssertEqual(TrainingPage.sentence(.lowNotLoad, level: -1, streak: 4, .en),
                       "Four nights in a row below your usual, and your week isn't heavy. Training may not be the reason: look at your sleep.")
        // No sentence sets a number, and none calls a day good or bad.
        for advice in [A.asPlanned, .roomLeft, .heavyWeek, .oneNight, .twoNights, .feel, .lowNotLoad, .easy] {
            for lang in Language.allCases {
                let s = TrainingPage.sentence(advice, level: -1, streak: 3, lang) ?? ""
                XCTAssertFalse(s.isEmpty)
                XCTAssertNil(s.rangeOfCharacter(from: .decimalDigits), s)
            }
        }
    }

    func testMeaning() throws {
        XCTAssertNil(Trail.meaning(level: 0, window: [Int](repeating: 0, count: 28), streak: 0, .tr))
        let window = [Int](repeating: 0, count: 23) + [-1, 0, -1, -2, -1]
        let one = try XCTUnwrap(Trail.meaning(level: -1, window: window, streak: 1, .tr))
        XCTAssertEqual(one.title, "Bu ne demek")
        XCTAssertEqual(one.lines.count, 3)
        XCTAssertTrue(one.lines[0].hasPrefix("Gece ölçülerin, vücudunun dün gece alışılmıştan biraz daha çok zorlanmış olabileceğini söylüyor."))
        XCTAssertEqual(one.lines[1], "Son 28 gecenin 4’ü böyleydi.")
        XCTAssertEqual(one.lines[2], "Tek gece çoğu zaman bir şey değiştirmez; üst üste birkaç gece sürerse dikkate değer.")
        let run = try XCTUnwrap(Trail.meaning(level: -2, window: window, streak: 3, .en))
        XCTAssertEqual(run.title, "What it means")
        XCTAssertTrue(run.lines[0].hasPrefix("Last night's measures say your body may have worked clearly harder"))
        XCTAssertEqual(run.lines[1], "4 of your last 28 nights were like this.")
        XCTAssertTrue(run.lines[2].hasPrefix("Three nights in a row now."))
        XCTAssertEqual(Trail.meaning(level: -1, window: window, streak: 2, .tr)?.lines[2], "İki gecedir böyle; bir gece daha sürerse dikkate değer.")
        // Over the range: no run to speak of; too few nights: no "how often".
        let above = try XCTUnwrap(Trail.meaning(level: 1, window: [Int](repeating: 0, count: 27) + [1], streak: 0, .tr))
        XCTAssertEqual(above.lines.count, 2)
        XCTAssertEqual(above.lines[1], "Son 28 gecede böyle olan tek gece bu.")
        XCTAssertEqual(Trail.meaning(level: -1, window: [0, 0, -1], streak: 1, .en)?.lines.count, 2)
        // On a history: only a night outside its range has one, and the trail carries today's.
        let person = SyntheticHealth(days: 200, seed: 7)
        let p = Pipeline(person.raw, age: 30, female: false)
        var seen = 0
        for d in 60..<200 {
            let level = p.recovery[d].level ?? 0, worded = p.recovery[d].status == .partial || p.recovery[d].status == .full
            let m = Trail.meaning(p, day: d, .tr)
            XCTAssertEqual(m != nil, worded && level != 0, "day \(d)")
            if let m {
                seen += 1
                XCTAssertGreaterThanOrEqual(m.lines.count, 2)
                XCTAssertEqual(Trail(p, firstDay: person.raw.firstDay, day: d, .tr).meaning, m)
            }
        }
        XCTAssertGreaterThan(seen, 10)
    }

    func testWhen() {
        let t = Self.day + 18 * 3600 + 5 * 60
        XCTAssertEqual(TrainingPage.when(t, todayStart: Self.day, .tr), "Bugün 18:05")
        XCTAssertEqual(TrainingPage.when(t - 86_400, todayStart: Self.day, .tr), "Dün 18:05")
        XCTAssertEqual(TrainingPage.when(t - 3 * 86_400, todayStart: Self.day, .tr), "Cuma 18:05")
        XCTAssertEqual(TrainingPage.when(t - 3 * 86_400, todayStart: Self.day, .en), "Friday 18:05")
        XCTAssertEqual(TrainingPage.when(t - 7 * 86_400, todayStart: Self.day, .tr), "30 Kas 18:05")
        XCTAssertEqual(TrainingPage.when(Self.day - 1, todayStart: Self.day, .en), "Yesterday 23:59")
    }

    func testWorkoutCurve() throws {
        let start = Self.day + 18 * 3600
        let w = RawData.WorkoutRecord(activity: "TraditionalStrengthTraining", start: start, end: start + 3600, minutes: 60, hrAvg: 125, hrMax: 150,
                                      zones: nil)
        // A reading every 5 seconds: half an hour at 100, half an hour at 150; a highest heart rate of 190.
        let samples = stride(from: 0, to: 3600, by: 5).map { RawData.HeartRate(time: start + $0, bpm: $0 < 1800 ? 100 : 150, motion: 0) }
        let c = try XCTUnwrap(WorkoutCurve(w, samples: samples, hrMax: 190, .tr))
        XCTAssertEqual(c.points.count, 90)
        XCTAssertEqual([c.low, c.high, c.from, c.to], ["100", "150", "18:00", "19:00"])
        XCTAssertEqual(c.points.first?[1], 0)
        XCTAssertEqual(c.points.last?[1], 1)
        XCTAssertEqual(c.zones.map(\.range), ["95–113", "114–132", "133–151", "152–170", "171+"])
        XCTAssertEqual(c.zones.map(\.minutes), ["30 dk", "0 dk", "30 dk", "0 dk", "0 dk"])
        XCTAssertEqual(c.zones.map(\.name).first, "1. bölge")
        XCTAssertEqual(c.zones[0].share, 1, accuracy: 1e-9)
        XCTAssertTrue(c.zonesNote.contains("190"))
        // Sparse readings (one every 10 minutes) count for half a minute each, not for the gap.
        let sparse = stride(from: 0, to: 3600, by: 600).map { RawData.HeartRate(time: start + $0, bpm: 120, motion: 0) }
        XCTAssertNil(WorkoutCurve(w, samples: sparse, hrMax: 190, .en))
        let some = stride(from: 0, to: 3600, by: 300).map { RawData.HeartRate(time: start + $0, bpm: 120, motion: 0) }
        let thin = try XCTUnwrap(WorkoutCurve(w, samples: some, hrMax: 190, .en))
        XCTAssertEqual(thin.zones.map(\.minutes), ["0 min", "6 min", "0 min", "0 min", "0 min"])
        // Readings outside the workout and senseless ones are left out; a senseless maximum falls back.
        let odd = samples + [RawData.HeartRate(time: start - 60, bpm: 200, motion: 0), RawData.HeartRate(time: start + 60, bpm: .nan, motion: 0),
                             RawData.HeartRate(time: start + 61, bpm: 900, motion: 0)]
        XCTAssertEqual(WorkoutCurve(w, samples: odd, hrMax: .nan, .tr)?.high, "150")
    }

    func testPageOnAHistory() throws {
        let person = SyntheticHealth(days: 200, seed: 7)
        let raw = person.raw
        let p = Pipeline(raw, age: 30, female: false)
        let day = 199, todayStart = raw.firstDay + day * 86_400
        for lang in Language.allCases {
            let s = p.snapshot(on: day)
            let trends = TrendsPage([], pipeline: p, day: day, monitor: s.monitor, todayStart: todayStart, lang)
            let page = TrainingPage(p, snapshot: s, trends: trends, workouts: raw.workouts, firstDay: raw.firstDay, day: day, lang)
            XCTAssertEqual(page.title, lang == .tr ? "Antrenman" : "Training")
            XCTAssertEqual(page.points.count, 56)
            XCTAssertTrue(page.points.contains { $0.mean != nil && $0.low != nil })
            XCTAssertEqual(page.todayStart, todayStart)
            XCTAssertFalse(page.workouts.isEmpty)
            XCTAssertEqual(page.workouts.map(\.record.start), page.workouts.map(\.record.start).sorted(by: >))
            XCTAssertTrue(page.workouts.allSatisfy { $0.record.start >= todayStart - 55 * 86_400 && !$0.minutes.isEmpty && !$0.name.isEmpty })
            XCTAssertTrue(page.workouts.contains { $0.load != nil })
            XCTAssertEqual(Set(page.workouts.map(\.id)).count, page.workouts.count)
            XCTAssertTrue((lang == .tr ? ["Hafif bir hafta", "Alışılmış bir hafta", "Ağır bir hafta"]
                                       : ["A light week", "A usual week", "A heavy week"]).contains(page.headline), page.headline)
            XCTAssertTrue(page.sentence.hasPrefix(lang == .tr ? "Son 7 günde " : "") && page.sentence.contains(lang == .tr ? "Yükün" : "Your load"), page.sentence)
            XCTAssertEqual(page.today.title, lang == .tr ? "Bugün" : "Today")
            XCTAssertNotNil(page.today.weekSide)
            XCTAssertFalse(page.today.nightWord.isEmpty)
            XCTAssertEqual(page.hrMax, s.load.maxHR)
            // The same loads as the Load page's rows for the last week.
            let details = Details(p, snapshot: s, today: Today(s, firstDay: raw.firstDay, lang), trends: trends, firstDay: raw.firstDay, day: day,
                                  workouts: raw.workouts, stages: nil, night: nil, updatedAt: nil, lang)
            XCTAssertEqual(Array(page.workouts.prefix(details.load.workouts.count).map(\.load)), details.load.workouts.map(\.load))
            // With the sample log: each session is the title of its workout's row, and the button names what comes next.
            let log = LiftLog.sample(workouts: raw.workouts)
            let rows = page.rows(log, lang)
            XCTAssertEqual(rows.count, page.workouts.count)
            XCTAssertEqual(rows.map(\.id).count, Set(rows.map(\.id)).count)
            let named = rows.filter { $0.session != nil }
            XCTAssertGreaterThan(named.count, 10)
            XCTAssertTrue(named.allSatisfy { ["Push", "Pull", "Legs"].contains($0.title) && $0.meta.contains(" · ") && $0.workout != nil })
            XCTAssertTrue(rows.filter { $0.session == nil }.allSatisfy { $0.title == $0.workout?.name })
            let start = page.start(log, now: todayStart + 12 * 3600, lang)
            XCTAssertNotNil(start.name)
            XCTAssertEqual(start.others.count, 2)
            XCTAssertEqual(start.label, (lang == .tr ? "Bugünü yaz: " : "Write today: ") + (start.name ?? ""))
            XCTAssertNotEqual(start.name, log.sessions.last?.name)
            XCTAssertEqual(page.start(LiftLog(), now: todayStart, lang).label, lang == .tr ? "İlk antrenmanını yaz" : "Write your first session")
            // A session with no workout near it (written at three in the night) has a row of its own.
            var alone = LiftLog()
            let squat = alone.lift(named: "Squat", low: 6, high: 10, sets: 3)
            let t = todayStart - 86_400 + 3 * 3600
            alone.save(.init(id: 1, time: t, name: "", entries: [.init(lift: squat.id, weight: 80, reps: [8, 8, 7])]))
            let own = try XCTUnwrap(page.rows(alone, lang).first { $0.workout == nil })
            XCTAssertEqual(own.title, lang == .tr ? "Antrenman" : "Workout")
            XCTAssertTrue(own.meta.hasSuffix(lang == .tr ? " · yazıldı" : " · written"))
            XCTAssertEqual(TrainingPage.lines(alone.sessions[0], log: alone, lang), [.init(label: "Squat", value: LiftWords.entry(alone.sessions[0].entries[0], lang))])
            XCTAssertEqual(page.start(alone, now: t + 3600, lang).label, lang == .tr ? "Bugünü yaz" : "Write today")
        }
    }

    func testHeroSentence() {
        let person = SyntheticHealth(days: 120, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        let load = p.loadCard(on: 119)
        func w(_ activity: String) -> RawData.WorkoutRecord {
            .init(activity: activity, start: 0, end: 60, minutes: 1, hrAvg: nil, hrMax: nil, zones: nil)
        }
        let week = [String](repeating: "TraditionalStrengthTraining", count: 4).map(w) + [w("Walking"), w("Hiking")]
        XCTAssertTrue(TrainingPage.sentence(week, load: load, .tr).hasPrefix("Son 7 günde dört antrenman, iki yürüyüş."))
        XCTAssertTrue(TrainingPage.sentence(week, load: load, .en).hasPrefix("Four workouts, two walks in the last 7 days."))
        XCTAssertTrue(TrainingPage.sentence([w("Walking")], load: load, .en).hasPrefix("One walk in the last 7 days."))
        XCTAssertTrue(TrainingPage.sentence([w("Running")], load: load, .tr).hasPrefix("Son 7 günde bir antrenman."))
        XCTAssertTrue(TrainingPage.sentence([], load: load, .tr).hasPrefix("Son 7 günde antrenman yok."))
    }
}
