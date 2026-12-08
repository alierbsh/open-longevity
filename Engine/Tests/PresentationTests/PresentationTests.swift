import XCTest
@testable import Engine
@testable import Presentation
import SyntheticHealth

final class FormatTests: XCTestCase {
    /// Pairs from the approved design's dictionary (design/sozluk-en.json).
    func testNumbersAndDurations() {
        XCTAssertEqual(Format.number(14.6, decimals: 1, .tr), "14,6")
        XCTAssertEqual(Format.number(14.6, decimals: 1, .en), "14.6")
        XCTAssertEqual(Format.number(0.1, decimals: 1, signed: true, .tr), "+0,1")
        XCTAssertEqual(Format.number(-0.3, decimals: 1, .en), "\u{2212}0.3")
        XCTAssertEqual(Format.number(10_500, .tr), "10.500")
        XCTAssertEqual(Format.number(10_500, .en), "10,500")
        XCTAssertEqual(Format.number(1.2, decimals: 1, .tr), "1,2")
        XCTAssertEqual(Format.percent(18, .tr), "%18")
        XCTAssertEqual(Format.percent(96, .en), "96%")
        XCTAssertEqual(Format.duration(minutes: 425, .tr), "7 sa 05 dk")
        XCTAssertEqual(Format.duration(minutes: 425, .en), "7 h 05 min")
        XCTAssertEqual(Format.duration(minutes: 445, .tr), "7 sa 25 dk")
        XCTAssertEqual(Format.duration(minutes: 9, .tr), "9 dk")
        XCTAssertEqual(Format.duration(minutes: 300, .tr), "5 sa")
        XCTAssertEqual(Format.duration(minutes: 540, .en), "9 h")
        XCTAssertEqual(Format.hoursMinutes(440), "7:20")
        XCTAssertEqual(Format.clock(23 * 3600 + 48 * 60), "23:48")
    }

    func testDates() {
        let dec7 = 1_796_601_600    // 7 December 2026, a Monday
        XCTAssertEqual(Format.Day(dec7), Format.Day(dec7 + 86_399))
        XCTAssertEqual(Format.Day(dec7).weekday, 0)
        XCTAssertEqual(Format.dateTime(dec7 + 16 * 3600 + 5 * 60, .tr), "Pazartesi, 7 Aralık · 16:05")
        XCTAssertEqual(Format.dateTime(dec7 + 16 * 3600 + 5 * 60, .en), "Monday, December 7 · 16:05")
        XCTAssertEqual(Format.shortDate(dec7, .tr), "Pzt 7 Ara")
        XCTAssertEqual(Format.shortDate(dec7, .en), "Mon, Dec 7")
        XCTAssertEqual(Format.dayMonth(dec7 - 6 * 86_400, .tr), "1 Ara")
        XCTAssertEqual(Format.dayMonth(dec7 - 21 * 86_400, .en), "Nov 16")
        XCTAssertEqual(Format.dayMonth(1_767_571_200, .tr), "5 Oca")     // 5 January 2026
        XCTAssertEqual(Format.Day(951_782_400).month, 2)                 // 29 February 2000
        XCTAssertEqual(Format.Day(951_782_400).day, 29)
    }

    func testTurkishPossessive() {
        let expected = [1: "1’i", 2: "2’si", 3: "3’ü", 4: "4’ü", 5: "5’i", 6: "6’sı", 7: "7’si", 8: "8’i", 9: "9’u",
                        10: "10’u", 14: "14’ü", 20: "20’si", 30: "30’u", 40: "40’ı", 60: "60’ı", 90: "90’ı", 100: "100’ü",
                        180: "180’i", 1000: "1000’i", 0: "0’ı"]
        for (n, s) in expected { XCTAssertEqual(Format.trPossessive(n), s) }
    }
}

final class TodayTests: XCTestCase {
    /// The mockup's day: every input usual, last night 7 h 05 min against a typical 7 h 20 min.
    static func mockup(recovery state: Recovery.Status = .full, rangeNights: Int = 28) -> Snapshot {
        let readings: [Recovery.Input: Snapshot.Reading] = [
            .sleepHR: .init(value: 52, low: 51, high: 55, z: 0.2, state: .ready),
            .hrv: .init(value: Foundation.log(61), low: Foundation.log(52), high: Foundation.log(70), z: 0.3, state: .ready),
            .resp: .init(value: 14.6, low: 13.8, high: 14.8, z: 0.6, state: .ready),
            .wtemp: .init(value: 0.1, low: -0.3, high: 0.3, z: 0.4, state: .ready)]
        return Snapshot(
            day: 336,
            recovery: .init(state: state, value: 0.3, level: 0, inputs: 4, inputStates: [:], readings: readings, rangeNights: rangeNights,
                            hrvWindows: 23, hrvNights: 5, eveningContext: false),
            sleep: .init(state: .full, minutesAsleep: 425, typicalMinutes: 440, targetMinutes: 440, balance7: -15, regularity14: 88,
                         onsetSpread14: 23, brokenNight: false),
            load: .init(state: .full, today: 18, week: 265, bandLow: 210, bandHigh: 350, todayLow: 0, todayHigh: 95, label: 0,
                        maxHR: 187, maxHRObserved: false),
            daytime: .init(state: .full, restingHR: 58, stripEpisodes: 0, still: .flagAndSteps),
            monitor: .init(state: .full, vitals: 6, out: 0, flag: false, changing: [.resp], drift: [.resp: 1.2], outside: []),
            healthspan: Healthspan.Reading(assessment: .init(state: .calibrating, value: nil, low: nil, high: nil, contributions: [:],
                                                             missing: [], early: false),
                                           historyDays: 20, windowDays: nil, direction: nil, kgDefault: false, ageExtrapolated: true))
    }

    static let firstDay = 1_767_571_200    // 5 January 2026: day 336 is Monday 7 December

    func testTheMockupDayInBothLanguages() {
        let s = Self.mockup()
        let tr = Today(s, firstDay: Self.firstDay, updatedAt: Self.firstDay + 336 * 86_400 + 7 * 3600 + 42 * 60, .tr)
        let en = Today(s, firstDay: Self.firstDay, updatedAt: Self.firstDay + 336 * 86_400 + 7 * 3600 + 42 * 60, .en)
        XCTAssertEqual(tr.date, "Pazartesi, 7 Aralık")
        XCTAssertEqual(en.date, "Monday, December 7")
        XCTAssertEqual(tr.updated, "güncellendi 07:42")
        XCTAssertEqual(tr.sentence, "Uyku nabzın ve HRV’n alışılmış aralığında. Dün gece tipik sürenden 15 dakika kısa uyudun.")
        XCTAssertEqual(en.sentence, "Your sleeping heart rate and HRV are in their usual range. You slept 15 minutes less than on a typical night.")
        XCTAssertEqual(tr.recovery.word, "Alışılmış")
        XCTAssertEqual(en.recovery.word, "Usual")
        XCTAssertEqual(tr.recovery.evidence, "4 girdinin 4’ü · 28 gecelik aralık")
        XCTAssertEqual(en.recovery.evidence, "4 of 4 inputs · 28-night range")
        XCTAssertEqual(tr.recovery.chips.map(\.usual), ["alışılmış 51–55", "alışılmış 52–70", "alışılmış 13,8–14,8", "alışılmış \u{2212}0,3 / +0,3"])
        XCTAssertEqual(en.recovery.chips.map(\.usual), ["usual 51–55", "usual 52–70", "usual 13.8–14.8", "usual \u{2212}0.3 / +0.3"])
        XCTAssertEqual(tr.recovery.chips.map(\.value), ["52", "61", "14,6", "+0,1"])
        XCTAssertEqual(tr.sleep.sentence, "Dün gece 7 sa 05 dk. Son 7 gece tipik sürenin 15 dk altında.")
        XCTAssertEqual(en.sleep.sentence, "7 h 05 min last night. The last 7 nights ran 15 min below your typical.")
        XCTAssertEqual(tr.sleep.typical, "tipik 7:20")
        XCTAssertEqual(en.sleep.typical, "typical 7:20")
        XCTAssertEqual(tr.load.week, "7 günlük yük 265; alışılmış aralık 210 ile 350 arası")
        XCTAssertEqual(en.load.week, "7-day load 265; usual range 210 to 350")
        XCTAssertEqual(tr.load.todayRange, "bugünün aralığı 0–95")
        XCTAssertEqual(en.load.todayRange, "today's range 0–95")
        XCTAssertEqual(tr.load.advice, "Haftayı alışılmış aralığında tutmak için bugün 0–95 arası yük yeterli.")
        XCTAssertEqual(en.load.advice, "Anything from 0 to 95 today keeps your week in its usual range.")
        XCTAssertEqual(tr.load.today, "Bugün şu ana kadar 18")
        XCTAssertEqual(en.load.today, "18 so far today")
        XCTAssertEqual(tr.vitals.text, "6/6 alışılmış · solunum yukarı kayıyor")
        XCTAssertEqual(en.vitals.text, "6/6 usual · respiration drifting up")
        XCTAssertEqual(tr.daytime.text, "gündüz değeri 58 atım/dk")
        XCTAssertEqual(en.daytime.text, "daytime value 58 bpm")
        XCTAssertTrue(tr.context.isEmpty)
    }

    func testCalibratingAndMissing() {
        let c = Today(Self.mockup(recovery: .calibrating, rangeNights: 6), firstDay: Self.firstDay, .tr)
        XCTAssertEqual(c.recovery.word, "Kalibre oluyor")
        XCTAssertEqual(c.recovery.evidence, "14 gecenin 6’sı")
        XCTAssertNil(c.recovery.position)
        XCTAssertEqual(c.sentence, "Kişisel aralıkların oluşuyor: 14 gecenin 6’sı.")
        let e = Today(Self.mockup(recovery: .calibrating, rangeNights: 6), firstDay: Self.firstDay, .en)
        XCTAssertEqual(e.recovery.evidence, "6 of 14 nights")
        let n = Today(Self.mockup(recovery: .noData), firstDay: Self.firstDay, .tr)
        XCTAssertEqual(n.recovery.word, "Veri yok")
        XCTAssertEqual(n.sentence, "Dün geceden veri yok.")
    }

    func testGlance() throws {
        let g = Glance(Self.mockup(), updated: 7 * 3600)
        XCTAssertEqual(g.line(.tr), "Toparlanma alışılmış · Uyku kısa")
        XCTAssertEqual(g.line(.en), "Recovery usual · Sleep short")
        XCTAssertEqual(try JSONDecoder().decode(Glance.self, from: JSONEncoder().encode(g)), g)
        XCTAssertEqual(Glance(Self.mockup(recovery: .calibrating, rangeNights: 3)).line(.en), "Recovery calibrating · Sleep short")
    }

    /// Every day of a synthetic history reads, in both languages, without a hole.
    func testEveryDayOfASyntheticHistory() {
        let person = SyntheticHealth(days: 60, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        for d in 0..<60 {
            let s = p.snapshot(on: d, direction: false)
            for lang in Language.allCases {
                let t = Today(s, firstDay: person.raw.firstDay, lang)
                XCTAssertFalse(t.sentence.isEmpty)
                XCTAssertFalse(t.recovery.evidence.isEmpty)
                XCTAssertFalse([t.sentence, t.sleep.sentence, t.vitals.text, t.daytime.text].joined().contains("nil"), "day \(d)")
                if s.recovery.state == .calibrating { XCTAssertEqual(t.recovery.word, Words.calibrating(lang)) }
            }
        }
        let t = Today(p.snapshot(on: 40, direction: false), firstDay: person.raw.firstDay, .tr)
        XCTAssertEqual(t.recovery.state, .full)
        XCTAssertEqual(t.recovery.chips.filter { $0.usual != nil }.count, 4)
    }
}
