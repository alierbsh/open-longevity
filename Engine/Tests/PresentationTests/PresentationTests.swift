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
                                           historyDays: 20, windowDays: nil, direction: nil, kgDefault: false, ageExtrapolated: true,
                                           inputs: nil, suggestions: []))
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
        // The design's order: HRV first.
        XCTAssertEqual(tr.recovery.chips.map(\.usual), ["alışılmış 52–70", "alışılmış 51–55", "alışılmış 13,8–14,8", "alışılmış \u{2212}0,3 / +0,3"])
        XCTAssertEqual(en.recovery.chips.map(\.usual), ["usual 52–70", "usual 51–55", "usual 13.8–14.8", "usual \u{2212}0.3 / +0.3"])
        XCTAssertEqual(tr.recovery.chips.map(\.value), ["61", "52", "14,6", "+0,1"])
        XCTAssertEqual(tr.recovery.chips.map { (($0.dot ?? -1) * 1000).rounded() / 1000 }, [0.55, 0.533, 0.6, 0.567])
        XCTAssertTrue(tr.recovery.chips.allSatisfy(\.banded))
        // The design's header and small cards.
        XCTAssertEqual(tr.title, "Bugün")
        XCTAssertEqual(tr.sleepTile.value, "7:05")
        XCTAssertEqual(tr.sleepTile.detail, "tipik 7:20 · alışılmış")
        XCTAssertEqual(en.sleepTile.detail, "typical 7:20 · usual")
        XCTAssertEqual(tr.loadTile.value, "265")
        XCTAssertEqual(tr.loadTile.detail, "alışılmış 210–350")
        XCTAssertEqual(en.loadTile.caption, "Load · 7 days")
        XCTAssertEqual(tr.loadTile.first, "Sal")
        XCTAssertEqual(tr.night.summary, "6/6 alışılmış")
        XCTAssertEqual(tr.night.note, "Son 14 gece; bant kişisel aralığın. Solunum yukarı kayıyor.")
        XCTAssertEqual(en.night.note, "Last 14 nights; the band is your personal range. Respiration drifting up.")
        XCTAssertEqual(tr.night.tiles.map(\.label), ["Uyku nabzı", "HRV", "Solunum", "Sıcaklık", "SpO₂", "Gündüz"])
        XCTAssertEqual(tr.day.value, "dinlenme 58 atım/dk")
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

    /// Health gives wrist temperature in degrees: it reads as the difference from the middle of the usual range.
    func testWristTemperatureReadsAsDifferenceFromTheCenter() {
        let r = Snapshot.Reading(value: 35.8, low: 35.2, high: 35.8, z: 1, state: .ready)
        XCTAssertEqual(Today.chip(.wtemp, r, .en).value, "+0.3")
        XCTAssertEqual(Today.chip(.wtemp, r, .en).usual, "usual \u{2212}0.3 / +0.3")
        XCTAssertEqual(Today.chip(.wtemp, r, .tr).value, "+0,3")
        XCTAssertEqual(Today.chip(.wtemp, r, .tr).usual, "alışılmış \u{2212}0,3 / +0,3")
        // Before the range exists: degrees, without a sign.
        let early = Snapshot.Reading(value: 35.8, low: nil, high: nil, z: nil, state: .calibrating)
        XCTAssertEqual(Today.chip(.wtemp, early, .en).value, "35.8")
    }

    /// With a watch the daytime value forms through the day; without one there is nothing to wait for.
    func testDaytimeFormsThroughTheDay() {
        let morning = Snapshot.DaytimeCard(state: .noData, restingHR: nil, stripEpisodes: nil, still: .flagAndSteps)
        XCTAssertEqual(Today.daytime(morning, .tr).text, "Bugün henüz oluşmadı; gün içinde dolar.")
        XCTAssertEqual(Today.daytime(morning, .en).text, "Not ready yet today; fills in through the day.")
        let none = Snapshot.DaytimeCard(state: .noData, restingHR: nil, stripEpisodes: nil, still: .none)
        XCTAssertEqual(Today.daytime(none, .tr).text, "Veri yok")
        XCTAssertEqual(Today.daytime(none, .en).text, "No data")
    }

    func testCalibratingAndMissing() {
        let c = Today(Self.mockup(recovery: .calibrating, rangeNights: 6), firstDay: Self.firstDay, .tr)
        // Design B_States: from the 5th night a provisional position on a dashed band, the word on night 14.
        XCTAssertEqual(c.recovery.word, "Kalibre oluyor")
        XCTAssertEqual(c.recovery.evidence, "Konum geçici, kelime yok")
        XCTAssertEqual(c.recovery.position, 0.3)
        XCTAssertEqual(c.recovery.progress, 6)
        XCTAssertEqual(c.recovery.progressText, "14 gecenin 6’sı")
        XCTAssertEqual(c.sentence, "Kişisel aralıkların oluşuyor: 14 gecenin 6’sı.")
        let e = Today(Self.mockup(recovery: .calibrating, rangeNights: 6), firstDay: Self.firstDay, .en)
        XCTAssertEqual(e.recovery.evidence, "Position provisional, no word yet")
        XCTAssertEqual(e.recovery.progressText, "6 of 14 nights")
        let n = Today(Self.mockup(recovery: .noData), firstDay: Self.firstDay, .tr)
        XCTAssertEqual(n.recovery.word, "Veri yok")
        XCTAssertEqual(n.sentence, "Dün geceden veri yok.")
        XCTAssertEqual(n.recovery.note, "Bu sabahın kartı boş kalır; geçmiş günler ve aralıklar etkilenmez.")
        XCTAssertEqual(n.recovery.parts?.count, 4)
        XCTAssertEqual(n.recovery.parts?.first?.text.hasPrefix("Gün içi"), true)
        XCTAssertEqual(c.recovery.note, "Kesik bant geçici aralık. En az 5 geceyle çizilir, 14. gecede oturur ve kelime gelir.")
        XCTAssertNil(c.recovery.parts)
        XCTAssertNil(Today(Self.mockup(), firstDay: Self.firstDay, .tr).recovery.note)
    }

    /// Design B_States: one input missing, and the flag on the night vitals.
    func testMissingInputAndFlag() {
        let s = Self.mockup()
        var readings = s.recovery.readings
        readings[.hrv] = .init(value: nil, low: nil, high: nil, z: nil, state: .noData)
        let r = Snapshot.RecoveryCard(state: .partial, value: 0.2, level: 0, inputs: 3, inputStates: [.hrv: .noData], readings: readings,
                                      rangeNights: 28, hrvWindows: 0, hrvNights: 0, eveningContext: false)
        XCTAssertEqual(Today.recovery(r, .tr).note,
                       "HRV için gecede en az 5 ölçüm penceresi gerekir; dün gece yeterli değildi. Sonuç kalan üç girdiden.")
        XCTAssertEqual(Today.recovery(r, .tr).evidence, "4 girdinin 3’ü · 28 gecelik aralık")
        readings[.hrv] = s.recovery.readings[.hrv]
        readings[.resp] = .init(value: nil, low: nil, high: nil, z: nil, state: .noData)
        let resp = Snapshot.RecoveryCard(state: .partial, value: 0.2, level: 0, inputs: 3, inputStates: [.resp: .noData], readings: readings,
                                         rangeNights: 28, hrvWindows: 23, hrvNights: 5, eveningContext: false)
        XCTAssertEqual(Today.recovery(resp, .en).note, "Respiration wasn't measured last night. The result uses the other 3.")
        let m = Snapshot.MonitorCard(state: .full, vitals: 6, out: 4, flag: true, changing: [], drift: [:],
                                     outside: [.sleepHR, .hrv, .resp, .wtemp])
        let card = Today.nightCard(m, .tr)
        XCTAssertTrue(card.attention)
        XCTAssertTrue(card.note.hasPrefix("Böyle toplu sapmalar bazen hastalık başlangıcıyla birlikte görülür."))
    }

    func testGlance() throws {
        let g = Glance(Self.mockup(), updated: 7 * 3600)
        XCTAssertEqual(g.line(.tr), "Toparlanma alışılmış · Uyku kısa")
        XCTAssertEqual(g.line(.en), "Recovery usual · Sleep short")
        XCTAssertEqual(try JSONDecoder().decode(Glance.self, from: JSONEncoder().encode(g)), g)
        XCTAssertEqual(Glance(Self.mockup(recovery: .calibrating, rangeNights: 3)).line(.en), "Recovery calibrating · Sleep short")
        // What the widgets write.
        XCTAssertEqual(g.word(.tr), "Alışılmış")
        XCTAssertEqual(g.sleepText, "7:05")
        XCTAssertEqual(g.sleepDetail(.tr), "tipik 7:20 · kısa")
        XCTAssertEqual(g.sleepDetail(.en), "typical 7:20 · short")
        XCTAssertEqual(g.loadText(.en), "265")
        XCTAssertEqual(g.loadDetail(.tr), "alışılmış hafta")
        XCTAssertEqual(g.loadDetail(.en), "usual week")
        XCTAssertEqual(g.scoresLine(.tr), "Uyku 7:05 · Yük 265")
        XCTAssertEqual(g.scoresLine(.en), "Sleep 7:05 · Load 265")
        XCTAssertEqual(g.updatedText(now: 10 * 3600, .tr), "bu sabah 07:00")
        XCTAssertEqual(g.updatedText(now: 10 * 3600, .en), "this morning 07:00")
        XCTAssertEqual(Glance(Self.mockup(), updated: 16 * 3600).updatedText(now: 17 * 3600, .tr), "bugün 16:00")
        XCTAssertEqual(g.updatedText(now: 86_400 + 3600, .tr), "dün 07:00")
        XCTAssertEqual(g.updatedText(now: 5 * 86_400, .en), "Jan 1 07:00")
        XCTAssertEqual(g.loadDayLabels(.tr)?.first, "Cum")
        XCTAssertEqual(g.loadDayLabels(.en)?.last, "today")
        XCTAssertNil(g.healthAge)
        XCTAssertNil(g.healthAxis)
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

/// Today's hero: fourteen nights on the band of the usual range, each with its words and rows.
final class TrailTests: XCTestCase {
    func testHeadlines() {
        XCTAssertEqual(Trail.headline(.full, level: 0, past: false, .tr), "Her zamanki gibisin")
        XCTAssertEqual(Trail.headline(.full, level: 0, past: true, .tr), "Alışılmış bir geceydi")
        XCTAssertEqual(Trail.headline(.full, level: 1, past: false, .tr), "Alışılmışın üstündesin")
        XCTAssertEqual(Trail.headline(.partial, level: -1, past: false, .tr), "Alışılmışın altındasın")
        XCTAssertEqual(Trail.headline(.full, level: 1, past: true, .tr), "Alışılmışın üstündeydin")
        XCTAssertEqual(Trail.headline(.full, level: -2, past: true, .tr), "Alışılmışın çok altındaydın")
        XCTAssertEqual(Trail.headline(.full, level: 0, past: false, .en), "Just like usual")
        XCTAssertEqual(Trail.headline(.full, level: 2, past: false, .en), "Well above your usual")
        XCTAssertEqual(Trail.headline(.full, level: -1, past: false, .en), "Below your usual")
        XCTAssertEqual(Trail.headline(.full, level: -2, past: true, .en), "You were well below your usual")
        XCTAssertEqual(Trail.headline(.calibrating, level: nil, past: false, .tr), "Aralığın oluşuyor")
        XCTAssertEqual(Trail.headline(.noData, level: nil, past: true, .en), "No data from that night")
    }

    func testRowsAgainstTheirOwnRanges() {
        let reading = Snapshot.Reading(value: 55, low: 51, high: 56, z: 0.6, state: .ready)
        let hr = Trail.measure(Today.chip(.sleepHR, reading, .tr), .tr)
        XCTAssertEqual([hr.value, hr.low, hr.high, hr.word], ["55", "51", "56", "alışılmış"])
        XCTAssertEqual(hr.side, 0)
        XCTAssertEqual(hr.dot!, 0.6, accuracy: 1e-9)
        let high = Trail.measure(Today.chip(.sleepHR, Snapshot.Reading(value: 59, low: 51, high: 56, z: 2.2, state: .ready), .en), .en)
        XCTAssertEqual([high.word, high.spoken(.en)], ["above usual", "Sleep HR 59 bpm, above usual. Usual range 51 to 56."])
        XCTAssertEqual(high.side, 1)
        XCTAssertEqual(Trail.measure(Today.chip(.hrv, nil, .tr), .tr).word, "ölçülmedi")

        let sleep = Snapshot.SleepCard(state: .full, minutesAsleep: 468, typicalMinutes: 425, targetMinutes: nil, balance7: nil,
                                       regularity14: nil, onsetSpread14: nil, brokenNight: nil)
        let row = Trail.sleep(sleep, .tr)
        XCTAssertEqual([row.value, row.word, row.low, row.high], ["7:48", "tipiğinden uzun", "6:35", "7:35"])
        XCTAssertEqual(row.dot!, (468.0 - 305) / 240, accuracy: 1e-9)
        let load = Snapshot.LoadCard(state: .full, today: 20, week: 247, bandLow: 310, bandHigh: 520, todayLow: nil, todayHigh: nil,
                                     label: -1, maxHR: 190, maxHRObserved: true)
        let week = Trail.load(load, .en)
        XCTAssertEqual([week.value, week.word, week.low, week.high], ["247", "light week", "310", "520"])
        XCTAssertEqual(week.side, -1)
        XCTAssertLessThan(week.dot!, week.bandFrom!)
    }

    func testFourteenNightsOfASyntheticHistory() throws {
        let person = SyntheticHealth(days: 60, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        for lang in Language.allCases {
            let trail = Trail(p, firstDay: person.raw.firstDay, day: 59, lang)
            XCTAssertEqual(trail.nights.count, Trail.count)
            XCTAssertEqual(trail.nights.map(\.daysAgo), Array((0..<14).reversed()))
            let last = try XCTUnwrap(trail.nights.last)
            let s = p.snapshot(on: 59, direction: false)
            XCTAssertEqual(last.position, s.recovery.value.map { min(max($0, -3), 3) })
            XCTAssertEqual(last.sentence, Today(s, firstDay: person.raw.firstDay, lang).sentence)
            XCTAssertEqual(last.measures.map(\.kind), [.hrv, .sleepHR, .resp, .wtemp, .sleep, .load])
            for night in trail.nights {
                XCTAssertFalse(night.headline.isEmpty)
                XCTAssertFalse(night.measures.contains { $0.word.isEmpty })
                for m in night.measures {
                    if let dot = m.dot { XCTAssertTrue((0...1).contains(dot)) }
                    if let side = m.side, let dot = m.dot, let from = m.bandFrom, let to = m.bandTo {
                        XCTAssertEqual(side, dot > to ? 1 : (dot < from ? -1 : 0), "\(m.kind) on day \(night.day)")
                    }
                }
            }
        }
        // A short history: as many nights as there are.
        XCTAssertEqual(Trail(p, firstDay: person.raw.firstDay, day: 5, .tr).nights.count, 6)
    }

    /// The widgets' summary carries each row's place and side, and the nights' places: no measurement in it.
    func testTheGlanceCarriesPlacesNotMeasurements() throws {
        let person = SyntheticHealth(days: 60, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        let s = p.snapshot(on: 59, direction: false)
        let g = Glance(s, age: 30, lang: .tr)
        let marks = try XCTUnwrap(g.marks)
        XCTAssertEqual(marks.map(\.kind), [.hrv, .sleepHR, .resp, .wtemp, .sleep, .load])
        let night = try XCTUnwrap(Trail(p, firstDay: person.raw.firstDay, day: 59, .tr).nights.last)
        for (mark, row) in zip(marks, night.measures) {
            XCTAssertEqual(mark.dot, row.dot)
            XCTAssertEqual(mark.side, row.side)
            XCTAssertEqual(Trail.word(mark.kind, side: mark.side, .tr), row.side == nil ? Words.noData(.tr) : row.word)
            XCTAssertEqual(Trail.name(mark.kind, .tr), row.name)
        }
        XCTAssertEqual(g.headline(.tr), night.headline)
        let json = String(decoding: try JSONEncoder().encode(marks), as: UTF8.self)
        XCTAssertFalse(json.contains("value"))
        XCTAssertEqual(g.mark(.hrv), marks.first)
        // The widgets' tint and Body Age words come from the same glance.
        XCTAssertEqual(g.side, g.recoveryLevel.map { $0.signum() })
        if let body = g.healthAge, let age = g.age {
            XCTAssertEqual(g.healthAgeStand(.tr), HealthspanPage.stand(body, age: age, .tr))
            let rings = try XCTUnwrap(g.rings(.tr))
            XCTAssertEqual(rings.age, age)
            XCTAssertEqual(rings.body, body)
        } else {
            XCTAssertNil(g.healthAgeStand(.tr))
        }
    }

    /// With the person's choice the summary also carries each row's number as Today writes it; without it, none.
    func testTheGlanceCarriesNumbersOnlyWhenAsked() throws {
        let person = SyntheticHealth(days: 60, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        let plain = Glance(p.snapshot(on: 59, direction: false), age: 30, lang: .tr)
        let night = try XCTUnwrap(Trail(p, firstDay: person.raw.firstDay, day: 59, .tr).nights.last)
        XCTAssertNil(plain.mark(.hrv)?.number)
        let numbered = plain.numbered(night.measures)
        let marks = try XCTUnwrap(numbered.marks)
        XCTAssertEqual(marks.map(\.kind), plain.marks?.map(\.kind))
        for (mark, row) in zip(marks, night.measures) {
            XCTAssertEqual(mark.value, row.value)
            XCTAssertEqual(mark.low, row.low)
            XCTAssertEqual(mark.high, row.high)
            // The place stays what it was.
            XCTAssertEqual(mark.dot, row.dot)
            XCTAssertEqual(mark.side, row.side)
            if let value = row.value {
                XCTAssertEqual(mark.number, row.unit.isEmpty ? value : "\(value) \(row.unit)")
            } else {
                XCTAssertNil(mark.number)
            }
        }
        // Something was measured that night, so there are numbers to show: "59 ms", "7:48 sa".
        XCTAssertEqual(numbered.mark(.hrv)?.unit, "ms")
        XCTAssertEqual(numbered.mark(.sleep)?.number?.hasSuffix(" sa"), true)
        XCTAssertEqual(numbered.mark(.load)?.number, numbered.mark(.load)?.value)
        // Nothing else in the glance changes, and the numbers survive the file.
        var stripped = numbered
        stripped.marks = plain.marks
        XCTAssertEqual(stripped, plain)
        XCTAssertEqual(try JSONDecoder().decode(Glance.self, from: JSONEncoder().encode(numbered)), numbered)
        // The switch's words.
        XCTAssertEqual(SettingsPage.Texts(.tr).widgetNumbers, "Widget’larda sayılar")
        XCTAssertEqual(SettingsPage.Texts(.en).widgetNumbers, "Numbers on widgets")
        XCTAssertTrue(SettingsPage.Texts(.en).widgetNumbersNote.contains("Lock Screen"))
    }

    func testHowBodyAgeStands() {
        XCTAssertEqual(HealthspanPage.stand(27.4, age: 30, .tr), "Yaşından genç duruyorsun")
        XCTAssertEqual(HealthspanPage.stand(29.4, age: 30, .tr), "Yaşından biraz genç duruyorsun")
        XCTAssertEqual(HealthspanPage.stand(30.02, age: 30, .tr), "Yaşınla aynı duruyorsun")
        XCTAssertEqual(HealthspanPage.stand(30.6, age: 30, .tr), "Yaşından biraz büyük duruyorsun")
        XCTAssertEqual(HealthspanPage.stand(33, age: 30, .en), "You look older than your age")
        XCTAssertEqual(HealthspanPage.stand(29.4, age: 30, .en), "You look a little younger than your age")
        XCTAssertEqual(HealthspanPage.stand(30, age: 30, .en), "You look your age")
    }

    func testTrendHeadline() {
        func metric(_ means: [Double], width: Double = 10) -> TrendsPage.Metric {
            TrendsPage.Metric(kind: .hrv, name: "HRV", caption: "HRV", unit: "ms",
                              days: means.map { TrendsPage.Point(value: $0, mean: $0, low: $0 - width / 2, high: $0 + width / 2) })
        }
        let rising = metric((0..<90).map { 41 + Double($0) * 13 / 89 })
        XCTAssertEqual(rising.headline(days: 90, .tr), "Üç ayda belirgin biçimde yükseldi")
        XCTAssertEqual(rising.headline(days: 90, .en), "Over three months, rose clearly")
        XCTAssertEqual(rising.lede(days: 90, .tr), "Dönemin başında 41 ms civarındaydı; şimdi 54 ms.")
        XCTAssertEqual(metric((0..<30).map { 50 - Double($0) * 4 / 29 }).headline(days: 30, .tr), "Bir ayda yavaş yavaş düştü")
        XCTAssertEqual(metric(Array(repeating: 50, count: 365)).headline(days: 365, .en), "Over a year, barely changed")
        XCTAssertEqual(metric([50, 51]).headline(days: 30, .tr), "Henüz bir eğilim yok")
    }
}

final class LongTermAndTrendsTests: XCTestCase {
    /// The design's person: in favour on steps, VO2 max, activity and resting heart rate, against on regularity.
    static let inputs = Healthspan.Inputs(steps: 10_520, mpa: 158, vpa: 26, strength: 290, sleepHours: 445.0 / 60, onsetSD: 64, rhr: 58,
                                          vo2: 49, kg: 80, kgDefault: false)

    static func reading(ageExtrapolated: Bool = true) -> Healthspan.Reading {
        let contributions: [Healthspan.Input: Double] = [.steps: -0.6, .activity: -0.3, .strength: 0, .sleep: 0, .regularity: 0.3,
                                                         .rhr: -0.1, .vo2: -0.5]
        return Healthspan.Reading(
            assessment: .init(state: .full, value: -0.8, low: -1.6, high: -0.5, contributions: contributions, missing: [], early: false),
            historyDays: 200, windowDays: 180, direction: .init(trend: .better, difference: -0.2, input: .regularity), kgDefault: false,
            ageExtrapolated: ageExtrapolated, inputs: inputs, suggestions: Healthspan.suggestions(inputs, age: 30, female: false))
    }

    /// The hero's picture: an arc a year, the person's age dashed, Body Age and its range among them.
    func testBodyAgeRings() throws {
        let tr = HealthspanPage(Self.reading(), age: 30.6, female: false, .tr)
        let en = HealthspanPage(Self.reading(), age: 30.6, female: false, .en)
        let r = try XCTUnwrap(tr.rings)
        XCTAssertEqual(r.age, 30)
        XCTAssertEqual(try XCTUnwrap(r.body), 29.2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.low), 28.068629150101522, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.high), 29.5, accuracy: 1e-9)
        XCTAssertTrue(r.favorable)
        XCTAssertEqual(r.legend, ["Body Age", "yaşın 30", "her yay bir yıl"])
        XCTAssertEqual(en.rings?.legend, ["Body Age", "age 30", "each arc is a year"])
        // Written under the baseline: the person's own age, then the decades with room beside it.
        XCTAssertEqual(r.ticks.map(\.years), [30, 20, 10])
        XCTAssertEqual(r.ticks.map(\.own), [true, false, false])
        // Radii: nothing at zero, the edge beyond everything drawn, later years further out and wider apart.
        XCTAssertEqual(r.radius(0), 0)
        XCTAssertEqual(r.radius(r.outer), 1, accuracy: 1e-12)
        XCTAssertLessThan(r.radius(30), 1)
        XCTAssertLessThan(r.radius(29.2), r.radius(30), "in the person's favour: inside the dashed arc")
        for year in 1..<30 {
            XCTAssertLessThan(r.radius(Double(year)), r.radius(Double(year + 1)))
            XCTAssertLessThan(r.radius(Double(year)) - r.radius(Double(year - 1)), r.radius(Double(year + 1)) - r.radius(Double(year)) + 1e-12)
        }
        // Against the person: outside the dashed arc, and the edge moves out to hold the range.
        let against = HealthspanPage.Rings(age: 52, body: 54.6, low: 53.5, high: 55.9, .tr)
        XCTAssertFalse(against.favorable)
        XCTAssertGreaterThan(against.radius(54.6), against.radius(52))
        XCTAssertLessThan(against.radius(55.9), 1)
        XCTAssertEqual(against.ticks.map(\.years), [52, 40, 30, 20, 10], "50 has no room beside 52")
        // A long life: the first decade is too close to the centre to write.
        XCTAssertEqual(HealthspanPage.Rings(age: 78, body: 74.2, low: 72.9, high: 75.6, .en).ticks.map(\.years), [78, 70, 60, 50, 40, 30, 20])
        // 90 has no room beside 95; from 30 inward the decades have no room beside each other, and none is written.
        XCTAssertEqual(HealthspanPage.Rings(age: 95, .en).ticks.map(\.years), [95, 80, 70, 60, 50, 40])
        XCTAssertEqual(HealthspanPage.Rings(age: 22, body: 21.3, low: 20.1, high: 21.9, .en).ticks.map(\.years), [22, 20, 10])
        XCTAssertEqual(HealthspanPage.Rings(age: 40, .en).ticks.map(\.years), [40, 30, 20, 10])
        // A range always holds its estimate, whatever it is given.
        let odd = HealthspanPage.Rings(age: 30, body: 29, low: 29.5, high: 28, .en)
        XCTAssertEqual(odd.low, 29); XCTAssertEqual(odd.high, 29)
        // No number yet: the years alone.
        let reading = Healthspan.Reading(
            assessment: .init(state: .calibrating, value: nil, low: nil, high: nil, contributions: [:], missing: [], early: false),
            historyDays: 12, windowDays: nil, direction: nil, kgDefault: false, ageExtrapolated: true, inputs: nil, suggestions: [])
        let waiting = HealthspanPage(reading, age: 30, female: false, .tr)
        XCTAssertNil(waiting.value)
        XCTAssertEqual(waiting.rings?.age, 30)
        XCTAssertNil(waiting.rings?.body)
        XCTAssertEqual(waiting.rings?.favorable, true)
        // An age nobody has (a birth date typed wrong) draws nothing, and nothing breaks.
        for age in [-5.0, 0.4, 130.9, 131, 2025.3] {
            let page = HealthspanPage(Self.reading(), age: age, female: false, .tr)
            XCTAssertEqual(page.rings == nil, !(1.0..<131).contains(age), "\(age)")
            XCTAssertNotNil(page.value)
        }
        // The picture survives the saved board.
        let saved = try JSONDecoder().decode(HealthspanPage.self, from: JSONEncoder().encode(tr))
        XCTAssertEqual(saved.rings, r)
    }

    func testHealthspanPage() {
        let tr = HealthspanPage(Self.reading(), age: 30, female: false, .tr)
        let en = HealthspanPage(Self.reading(), age: 30, female: false, .en)
        // Body Age for every age (decision of 9 December 2026); at 30 the interval is wider and a note says why.
        XCTAssertEqual(tr.sentence, "Son 180 gün, Body Age’in yaklaşık 29,2 (aralık 28,1 – 29,5); önerilere uyan birine göre 0,8 yıl lehine.")
        XCTAssertEqual(en.sentence, "Over the last 180 days, your Body Age is about 29.2 (range 28.1 – 29.5), 0.8 years in your favor compared with someone meeting the guidelines.")
        XCTAssertEqual(tr.value, "29,2")
        // The name is the same in both languages (11 December 2026).
        XCTAssertEqual(tr.label, "Body Age")
        XCTAssertEqual(en.label, "Body Age")
        XCTAssertEqual(tr.range, "aralık 28,1 – 29,5")
        XCTAssertEqual(en.range, "range 28.1 – 29.5")
        XCTAssertEqual(tr.difference, "yaşın 30 · 0,8 yıl lehine")
        XCTAssertEqual(en.difference, "age 30 · 0.8 years in your favor")
        XCTAssertEqual(tr.ageNote, "40 yaşın altında bu tahmin daha belirsiz.")
        XCTAssertEqual(en.ageNote, "Under 40, this estimate is less certain.")
        XCTAssertEqual(tr.status, "Tam · 180 günün 180’i · 7 girdinin 7’si · haftalık güncellenir")
        let pos = try! XCTUnwrap(tr.position)
        XCTAssertEqual(pos.estimate, 0.8, accuracy: 1e-12)
        XCTAssertEqual(pos.low, 0.5, accuracy: 1e-12)
        XCTAssertEqual(pos.high, 30 - 28.068629150101522, accuracy: 1e-9)
        XCTAssertEqual(en.status, "Complete · 180 of 180 days · 7 of 7 inputs · updated weekly")
        // At 45 the same years: no widening, no note. Completed years count, so 45.7 reads as 45.
        let older = HealthspanPage(Self.reading(ageExtrapolated: false), age: 45.7, female: false, .tr)
        XCTAssertEqual(older.value, "44,2")
        XCTAssertEqual(older.range, "aralık 43,4 – 44,5")
        XCTAssertEqual(older.difference, "yaşın 45 · 0,8 yıl lehine")
        XCTAssertNil(older.ageNote)
        XCTAssertEqual(tr.heading, "Son 180 gün · önerilere uyan birine göre")
        XCTAssertEqual(en.heading, "Last 180 days · vs. someone meeting the guidelines")
        XCTAssertEqual(tr.direction, "Lehine kayıyor")
        XCTAssertEqual(en.direction, "Moving in your favor")
        XCTAssertEqual(en.directionFavorable, true)
        XCTAssertEqual(tr.directionDetail, "son 4 hafta · en çok düzen")
        XCTAssertEqual(en.directionDetail, "last 4 weeks · mostly regularity")
        XCTAssertEqual(en.footnote, "Only inputs where several studies point the same way. An observational estimate, not a promise.")
        // The design's rows, in its order and words.
        XCTAssertEqual(tr.contributions.map(\.name), ["Adım", "VO₂ max", "Aktivite", "Dinlenme nabzı", "Uyku süresi", "Kuvvet", "Düzen"])
        XCTAssertEqual(en.contributions.map(\.name), ["Steps", "VO₂ max", "Activity", "Resting HR", "Sleep duration", "Strength", "Regularity"])
        XCTAssertEqual(tr.contributions.map(\.text), ["0,6 lehine", "0,5 lehine", "0,3 lehine", "0,1 lehine", "0", "0", "0,3 aleyhine"])
        XCTAssertEqual(en.contributions.map(\.text), ["0.6 in favor", "0.5 in favor", "0.3 in favor", "0.1 in favor", "0", "0", "0.3 against"])
        // Every bar on one axis: a year to either side unless a contribution is bigger.
        XCTAssertEqual(tr.contributionSpan, 1)
        XCTAssertEqual([tr.contributionAxisFavor, tr.contributionAxisAgainst, en.contributionAxisFavor, en.contributionAxisAgainst],
                       ["1 yıl lehine", "1 yıl aleyhine", "1 yr in favor", "1 yr against"])
        let e = Format.number(Healthspan.expectedVO2(age: 30, female: false, kg: 80), .tr)
        XCTAssertEqual(tr.contributions.map(\.definition), ["günde ort. 10.500 adım", "49; yaşına ve kilona göre beklenen \(e)",
                                                            "antrenmanda haftada 160 dk orta, 25 dk yüksek", "gündüz değeri 58 atım/dk",
                                                            "7 sa 25 dk; 7 saatin üstünde ek kazanç yok", "haftada 290 dk; 40 dakikada doyuyor",
                                                            "dalış saatin haftada 65 dk oynuyor"])
        XCTAssertEqual(en.contributions.map(\.definition), ["avg 10,500 steps a day", "49; \(e) expected for your age and weight",
                                                            "160 min moderate, 25 min vigorous a week in workouts", "daytime value 58 bpm",
                                                            "7 h 25 min; no extra gain above 7 hours", "290 min a week; benefit plateaus at 40",
                                                            "your sleep onset swings 65 min a week"])
        XCTAssertEqual([tr.axisFavor, tr.axisAgainst, en.axisFavor, en.axisAgainst],
                       ["4 yıl lehine", "4 yıl aleyhine", "4 yrs in favor", "4 yrs against"])
        XCTAssertEqual([tr.directionTitle, en.directionTitle, tr.changesTitle, en.changesTitle],
                       ["Gidişat · 6 ay", "Direction · 6 months", "Neyi değiştirsem", "What could I change"])
        // What could I change: the design's two cards (its numbers were drawn by hand; these are the model's).
        XCTAssertEqual(tr.changes.map(\.title), ["Yatış saatini sabitle", "Haftada +30 dk yüksek yoğunluk"])
        XCTAssertEqual(en.changes.map(\.title), ["Keep a steady bedtime", "+30 min vigorous a week"])
        XCTAssertEqual(tr.changes.map(\.detail), ["haftalık oynama 65 → 35 dk", "antrenman içinde"])
        XCTAssertEqual(en.changes.map(\.detail), ["weekly swing 65 → 35 min", "within workouts"])
        XCTAssertEqual(tr.changes.map(\.value), ["≈0,35", "≈0,25"])
        XCTAssertEqual(en.changes.map(\.value), ["≈0.35", "≈0.25"])
        XCTAssertEqual(tr.changes.first?.label, "yıl lehine")
        XCTAssertEqual(en.changes.first?.label, "years in your favor")
        XCTAssertNil(tr.noChange)
    }

    func testHealthspanStates() {
        let calibrating = Healthspan.Reading(assessment: .init(state: .calibrating, value: nil, low: nil, high: nil, contributions: [:],
                                                               missing: [], early: false),
                                             historyDays: 12, windowDays: nil, direction: nil, kgDefault: false, ageExtrapolated: true, inputs: nil,
                                             suggestions: [])
        XCTAssertEqual(HealthspanPage(calibrating, age: 30, female: false, .tr).status, "Kalibre oluyor · 30 günün 12’si")
        XCTAssertEqual(HealthspanPage(calibrating, age: 30, female: false, .en).sentence, "A first estimate needs 30 days; 12 of 30 so far.")
        XCTAssertNil(HealthspanPage(calibrating, age: 30, female: false, .tr).value)
    }

    func testTrendsWords() {
        let found = Effects.Result(outcome: .sleepHR, habit: .hardDay, yes: 137, no: 220, naive: -0.45, adjusted: -0.4, modelNights: 330,
                                   p: 0.004, q: 0.05, firstHalf: -0.3, secondHalf: -0.5, noise: 0.2, shown: true)
        let thin = Effects.Result(outcome: .recovery, habit: .lateBed, yes: 8, no: 280, naive: 0.1, adjusted: 0.1, modelNights: 270,
                                  p: 0.5, q: 0.9, firstHalf: 0.1, secondHalf: -0.1, noise: 0.3, shown: false)
        let tr = TrendsPage([found, thin], .tr), en = TrendsPage([found, thin], .en)
        XCTAssertEqual(tr.habits.first { $0.habit == .hardDay }?.findings, ["Ağır günlerin ardından gece nabzın alışılmışının biraz üstünde (137 gece)."])
        XCTAssertEqual(en.habits.first { $0.habit == .hardDay }?.findings, ["After hard days your sleeping heart rate runs a little above usual (137 nights)."])
        XCTAssertEqual(tr.habits.first { $0.habit == .lateBed }?.pending, "henüz belli değil: 12 gece daha")
        XCTAssertEqual(en.habits.first { $0.habit == .lateBed }?.pending, "not clear yet: 12 more nights")
        XCTAssertEqual(tr.note, "Bu bir birliktelik; neden olduğunu göstermez.")
        let mixed = Effects.Result(outcome: .hrv, habit: .weekend, yes: 90, no: 250, naive: 0.1, adjusted: 0.1, modelNights: 330,
                                   p: 0.3, q: 0.8, firstHalf: 0.2, secondHalf: -0.1, noise: 0.3, shown: false)
        let quiet = Effects.Result(outcome: .hrv, habit: .manySteps, yes: 110, no: 220, naive: 0.05, adjusted: 0.05, modelNights: 330,
                                   p: 0.4, q: 0.8, firstHalf: 0.05, secondHalf: 0.04, noise: 0.3, shown: false)
        let reasons = TrendsPage([mixed, quiet], .tr)
        XCTAssertEqual(reasons.habits.first { $0.habit == .weekend }?.pending, "henüz belli değil: ilk ve son geceler farklı yönde")
        XCTAssertEqual(reasons.habits.first { $0.habit == .manySteps }?.pending, "henüz belli değil: şimdilik rastlantıdan ayrılmıyor")
    }

    /// A year of a synthetic person: the long-term page and the built-in habit effect read in both languages.
    func testAYearOfASyntheticPerson() {
        var person = SyntheticHealth.Person()
        person.regularWeek = false
        let s = SyntheticHealth(days: 365, seed: 31, person: person)
        let p = Pipeline(s.raw, age: 30, female: false)
        for lang in Language.allCases {
            let page = HealthspanPage(p.healthspan(on: 364), age: 30, female: false, lang)
            XCTAssertEqual(page.state, .full)
            XCTAssertNotNil(page.value)
            XCTAssertTrue(page.contributions.allSatisfy { $0.definition != nil })
        }
        let results = Effects.compute(Effects.Inputs(p, workouts: s.raw.workouts, firstDay: s.raw.firstDay), end: 364, shifts: 200)
        let trends = TrendsPage(results, .en)
        XCTAssertTrue(trends.habits.first { $0.habit == .hardDay }!.findings.contains { $0.hasPrefix("After hard days your sleeping heart rate runs") })
    }
}

final class ChangeCardTests: XCTestCase {
    func testEveryCardInBothLanguages() {
        let x = Healthspan.Inputs(steps: 6200, mpa: 40, vpa: 26, strength: 10, sleepHours: 6, onsetSD: 64, rhr: 62, vo2: 40, kg: 80,
                                  kgDefault: false)
        let all = Healthspan.candidates(x, age: 30, female: false)
        XCTAssertEqual(Set(all.map(\.change)), Set(Healthspan.Change.allCases))
        func cards(_ lang: Language) -> [Healthspan.Change: [String]] {
            Dictionary(uniqueKeysWithValues: all.map { s in
                let c = HealthspanPage.card(s, lang)
                return (s.change, [c.title, c.detail])
            })
        }
        let tr = cards(.tr), en = cards(.en)
        XCTAssertEqual(tr[.regularity], ["Yatış saatini sabitle", "haftalık oynama 65 → 35 dk"])
        XCTAssertEqual(en[.regularity], ["Keep a steady bedtime", "weekly swing 65 → 35 min"])
        XCTAssertEqual(tr[.vigorous], ["Haftada +30 dk yüksek yoğunluk", "antrenman içinde"])
        XCTAssertEqual(en[.vigorous], ["+30 min vigorous a week", "within workouts"])
        XCTAssertEqual(tr[.steps], ["Günde +1000 adım", "günlük ortalama 6200 → 7200"])
        XCTAssertEqual(en[.steps], ["+1000 steps a day", "daily average 6200 → 7200"])
        XCTAssertEqual(tr[.strength], ["Haftada +30 dk kuvvet", "haftada 10 → 40 dk"])
        XCTAssertEqual(en[.strength], ["+30 min strength a week", "10 → 40 min a week"])
        XCTAssertEqual(tr[.sleep], ["Her gece +30 dk uyku", "6 sa → 6 sa 30 dk"])
        XCTAssertEqual(en[.sleep], ["+30 min sleep a night", "6 h → 6 h 30 min"])
    }

    func testApproximateYears() {
        XCTAssertEqual(HealthspanPage.approx(0.3399, .tr), "≈0,35")
        XCTAssertEqual(HealthspanPage.approx(0.2261, .en), "≈0.25")
        XCTAssertEqual(HealthspanPage.approx(0.29, .tr), "≈0,3")
        XCTAssertEqual(HealthspanPage.approx(1.23, .tr), "≈1,2")
    }

    func testNothingStandsOut() {
        let x = Healthspan.Inputs(steps: 12_000, mpa: 300, vpa: 80, strength: 60, sleepHours: 7.5, onsetSD: 30, rhr: 55, vo2: 50, kg: 75,
                                  kgDefault: false)
        let r = Healthspan.Reading(
            assessment: Healthspan.assess(x, age: 30, female: false, historyDays: 200), historyDays: 200, windowDays: 180, direction: nil,
            kgDefault: false, ageExtrapolated: true, inputs: x, suggestions: Healthspan.suggestions(x, age: 30, female: false))
        XCTAssertTrue(r.suggestions.isEmpty)
        XCTAssertEqual(HealthspanPage(r, age: 30, female: false, .tr).noChange, "Şimdilik öne çıkan bir değişiklik yok.")
        XCTAssertEqual(HealthspanPage(r, age: 30, female: false, .en).noChange, "Nothing stands out to change right now.")
    }

    /// A year of a synthetic person: whatever is named passes the rule, at most two, largest first.
    func testAYearOfASyntheticPerson() {
        var person = SyntheticHealth.Person()
        person.regularWeek = false
        let s = SyntheticHealth(days: 365, seed: 31, person: person)
        let p = Pipeline(s.raw, age: 30, female: false)
        for day in stride(from: 40, through: 364, by: 54) {
            let r = p.healthspan(on: day)
            XCTAssertLessThanOrEqual(r.suggestions.count, Healthspan.suggestionLimit)
            XCTAssertTrue(r.suggestions.allSatisfy { $0.least > 0 && $0.years >= Healthspan.suggestionMinYears })
            XCTAssertEqual(r.suggestions.map(\.years), r.suggestions.map(\.years).sorted(by: >))
            let page = HealthspanPage(r, age: 30, female: false, .tr)
            XCTAssertEqual(page.changes.count, r.suggestions.count)
            XCTAssertEqual(page.noChange == nil, !r.suggestions.isEmpty || page.value == nil)
        }
    }
}

final class OnboardingTests: XCTestCase {
    func testPagesInBothLanguages() {
        let tr = Onboarding(.tr), en = Onboarding(.en)
        XCTAssertEqual(tr.pills, ["Hesap yok", "Bulut yok", "Açık kaynak"])
        XCTAssertEqual(en.start, "Start")
        XCTAssertEqual(tr.howTitle, "Başkasıyla değil, kendinle kıyaslar")
        // The app shows a Body Age, so this page promises only what holds: no population averages for the daily values.
        XCTAssertEqual(tr.howLead, "Günlük değerlerin senin son haftalarınla karşılaştırılır; nüfus ortalamasıyla değil.")
        XCTAssertEqual(en.howLead, "Your daily values are compared with your own recent weeks, not with population averages.")
        XCTAssertEqual(tr.wordsLead.map(\.text).joined(), "Önce kelime gelir: alışılmış, altında, üstünde. Sayılar ayrıntıda.")
        XCTAssertEqual(en.wordsLead.filter(\.bold).map(\.text), ["usual", "below", "above"])
        XCTAssertEqual(tr.uses.map(\.partName), ["Toparlanma", "Uyku", "Yük", "Uzun vade", "Uzun vade"])
        XCTAssertEqual(en.connect, "Connect Health")
        XCTAssertEqual(tr.sampleHealthAge, "28,8")
    }

    func testDatesSince() {
        let june10 = 1_781_049_600    // 10 June 2026
        XCTAssertEqual(Format.sinceTurkish(june10), "10 Haziran’dan")
        XCTAssertEqual(Format.monthDay(june10), "June 10")
        XCTAssertEqual(Format.sinceTurkish(june10 + 52 * 86_400), "1 Ağustos’tan")
        XCTAssertEqual(Format.sinceTurkish(june10 + 113 * 86_400), "1 Ekim’den")
    }

    /// A history that starts with the read: every row complete, every part ready, the whole span covered.
    func testPreparationOfASyntheticHistory() {
        let person = SyntheticHealth(days: 200, seed: 7)
        let p = Pipeline(person.raw, age: 30, female: false)
        let tr = Preparation(p, firstDay: person.raw.firstDay, day: 199, historyDays: 200, .tr)
        let en = Preparation(p, firstDay: person.raw.firstDay, day: 199, historyDays: 200, .en)
        XCTAssertEqual(tr.rows.count, 5)
        XCTAssertEqual(tr.rows.first?.name, "Uyku")
        XCTAssertTrue(tr.rows[0].complete)
        XCTAssertTrue(tr.rows[0].count.hasSuffix(" gece"))
        XCTAssertEqual(en.title, "Your history is read")
        XCTAssertEqual(tr.lead, "Apple Watch verin okunan 200 günün tamamında var. Aralıkların hemen oturur.")
        XCTAssertEqual(tr.pills.map(\.ready), [true, true, true, true])
        XCTAssertEqual(en.pills.map(\.text), ["Recovery ready", "Sleep ready", "Load ready", "Healthspan ready"])
    }

    /// A short history: the rows count what there is, and Healthspan is still being worked out.
    func testPreparationOfAShortHistory() {
        let person = SyntheticHealth(days: 20, seed: 7)
        let p = Pipeline(person.raw, age: 30, female: false)
        let tr = Preparation(p, firstDay: person.raw.firstDay, day: 19, historyDays: 20, .tr)
        XCTAssertEqual(tr.pills.last?.text, "Uzun vade hesaplanıyor")
        XCTAssertFalse(tr.pills.last!.ready)
    }
}

/// The design's Today cards on a synthetic history.
final class TodayCardsTests: XCTestCase {
    static let person = SyntheticHealth(days: 200, seed: 7)
    /// As the app builds it: a ledger, whose last day (today) is still going.
    static let pipeline: Pipeline = {
        let raw = person.raw
        var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
        ledger.advance(to: raw.days - 1, age: 30, female: false) { raw.slice($0, count: raw.days) }
        return Pipeline(ledger, age: 30, female: false)
    }()

    func testLastNightsStages() throws {
        let raw = Self.person.raw
        let e = try XCTUnwrap(Self.pipeline.nights.main[199])
        let spans = Nights.stages(raw, of: e)
        XCTAssertFalse(spans.isEmpty)
        XCTAssertEqual(spans.first?.start, e.onset)
        XCTAssertTrue(spans.allSatisfy { $0.stage != .inBed && $0.start >= e.onset && $0.end <= e.wake && $0.end > $0.start })
        XCTAssertEqual(zip(spans, spans.dropFirst()).filter { $0.0.end > $0.1.start }.count, 0)
    }

    func testTheCardsOfADay() throws {
        let raw = Self.person.raw, p = Self.pipeline
        let s = p.snapshot(on: 199, direction: false)
        let start = raw.firstDay + 199 * 86_400
        let stages = Nights.stages(raw, of: try XCTUnwrap(p.nights.main[199]))
        let t = Today(s, firstDay: raw.firstDay, updatedAt: start + 16 * 3600,
                      workouts: raw.workouts.filter { $0.end > start && $0.start < start + 86_400 }, stages: stages, .tr)
        XCTAssertEqual(t.sleepTile.stages.reduce(0) { $0 + $1.share }, 1, accuracy: 1e-9)
        XCTAssertNotNil(t.sleepTile.onset)
        XCTAssertTrue(t.hero.morning?.hasPrefix("bu sabah") == true)
        XCTAssertEqual(t.loadTile.bars.count, 7)
        let chart = try XCTUnwrap(t.day.chart)
        XCTAssertFalse(chart.band.isEmpty)
        XCTAssertFalse(chart.line.isEmpty)
        XCTAssertEqual(chart.now, 16)
        XCTAssertTrue(chart.low < chart.high)
        XCTAssertTrue(t.day.note.hasPrefix("Yeşil bant saatin alışılmış aralığı."))
        XCTAssertEqual(t.night.tiles.count, 6)
        let hr = t.night.tiles[0]
        XCTAssertNotNil(hr.value)
        XCTAssertEqual(hr.points.count, Pipeline.vitalNights)
        XCTAssertTrue(hr.points.compactMap { $0 }.allSatisfy { (0...1).contains($0) })
        XCTAssertNotNil(hr.bandLow)
    }

    /// Hours with no usual value yet: no band, and the note says when it comes.
    func testAnEarlyDayHasNoBand() {
        let short = SyntheticHealth(days: 6, seed: 7)
        let p = Pipeline(short.raw, age: 30, female: false)
        let t = Today(p.snapshot(on: 5, direction: false), firstDay: short.raw.firstDay, .en)
        XCTAssertTrue(t.day.chart?.band.isEmpty ?? true)
        XCTAssertTrue(t.day.note.hasPrefix("Each hour's usual range is drawn after"))
    }
}

/// The design's Trends screen: metric charts, what changed, effect bars.
final class TrendsChartsTests: XCTestCase {
    func testMetricsOverAYear() throws {
        let p = TodayCardsTests.pipeline
        let page = TrendsPage(Effects.compute(Effects.Inputs(p, workouts: TodayCardsTests.person.raw.workouts,
                                                             firstDay: TodayCardsTests.person.raw.firstDay), end: 199, shifts: 50),
                              pipeline: p, day: 199, monitor: p.snapshot(on: 199, direction: false).monitor, .tr)
        XCTAssertEqual(page.metrics.map(\.kind), TrendsPage.MetricKind.allCases)
        XCTAssertTrue(page.metrics.allSatisfy { $0.days.count == 200 })
        let hrv = page.metrics[0]
        XCTAssertEqual(hrv.caption, "HRV · 7 günlük ortalama")
        XCTAssertNotNil(hrv.days.last?.mean)
        XCTAssertNotNil(hrv.days.last?.low)
        let s = hrv.summary(days: 90, .tr)
        XCTAssertNotNil(s.value)
        XCTAssertTrue(s.change?.hasSuffix(" ms · 90 gün") == true)
        XCTAssertEqual(page.periods.map(\.label), ["1A", "3A", "6A", "1Y"])
        XCTAssertFalse(page.effects.isEmpty)
        XCTAssertTrue(page.effects.allSatisfy { $0.low <= $0.estimate && $0.estimate <= $0.high && (-1...1).contains($0.estimate) })
        XCTAssertEqual(page.title, "Eğilimler")
    }

    func testWhatChanged() {
        let m = TodayTests.mockup().monitor
        let tr = TrendsPage.changes(m, .tr), en = TrendsPage.changes(m, .en)
        XCTAssertEqual(tr.map(\.title), ["Solunum yukarı kayıyor"])
        XCTAssertEqual(tr.first?.detail, "Son 28 gece, önceki 90 geceden 1,2 yayılım yüksek; alışılmış aralık içinde.")
        XCTAssertEqual(en.first?.detail, "The last 28 nights are 1.2 spreads higher than the 90 before; within the usual range.")
        XCTAssertEqual(tr.first?.favorable, false)
    }
}

/// The pages behind Today's cards on a synthetic history.
final class DetailsTests: XCTestCase {
    static func details(_ lang: Language) throws -> Details {
        let raw = TodayCardsTests.person.raw, p = TodayCardsTests.pipeline
        let s = p.snapshot(on: 199, direction: false)
        let start = raw.firstDay + 199 * 86_400
        let e = try XCTUnwrap(p.nights.main[199])
        let stages = Nights.stages(raw, of: e)
        let day = raw.workouts.filter { $0.end > start && $0.start < start + 86_400 }
        let t = Today(s, firstDay: raw.firstDay, updatedAt: start + 16 * 3600, workouts: day, stages: stages, lang)
        let trends = TrendsPage(Effects.compute(Effects.Inputs(p, workouts: raw.workouts, firstDay: raw.firstDay), end: 199, shifts: 20),
                                pipeline: p, day: 199, monitor: s.monitor, todayStart: start, lang)
        return Details(p, snapshot: s, today: t, trends: trends, firstDay: raw.firstDay, day: 199, workouts: raw.workouts,
                       stages: stages, night: Nights.curve(raw, of: e), updatedAt: start + 16 * 3600, lang)
    }

    func testOvernightHeartRate() throws {
        let raw = TodayCardsTests.person.raw
        let e = try XCTUnwrap(TodayCardsTests.pipeline.nights.main[199])
        let c = try XCTUnwrap(Nights.curve(raw, of: e))
        XCTAssertGreaterThan(c.points.count, 50)
        XCTAssertTrue(c.points.allSatisfy { $0.minute > 0 && $0.minute < Double(e.wake - e.onset) / 60 })
        XCTAssertLessThanOrEqual(c.lowest, c.mean)
        XCTAssertTrue((e.onset...e.wake).contains(c.lowestAt))
    }

    func testRecovery() throws {
        let r = try Self.details(.tr).recovery
        XCTAssertEqual(r.title, "Toparlanma")
        XCTAssertEqual(r.subtitle, "Bu sabah · dün gecenin ana uykusundan")
        XCTAssertTrue(r.evidence.hasSuffix(" alışılmış aralığında"))
        XCTAssertEqual(r.inputs.map(\.name).count, 4)
        XCTAssertTrue(r.inputs.allSatisfy { $0.series.points.count == 14 })
        XCTAssertTrue(r.inputs.allSatisfy { $0.series.points.compactMap { $0 }.allSatisfy { (0...1).contains($0) } })
        let night = try XCTUnwrap(r.night)
        XCTAssertTrue(night.summary.contains(" atım/dk ortalama · en düşük "))
        XCTAssertTrue(night.points.allSatisfy { (0...1).contains($0[0]) && (0...1).contains($0[1]) })
        XCTAssertFalse(night.deep.isEmpty)
        XCTAssertEqual(r.sleepBars.count, 7)
        XCTAssertEqual(Set(r.dayLabels).count, 7)
        XCTAssertEqual(r.month.points.count, 30)
        XCTAssertEqual(r.facts.first?.label, "kişisel aralık")
    }

    func testSleep() throws {
        let s = try Self.details(.tr).sleep, en = try Self.details(.en).sleep
        XCTAssertTrue(s.subtitle.hasPrefix("Dün gece · "))
        XCTAssertNotNil(s.duration)
        XCTAssertTrue(["Alışılmış", "Kısa", "Uzun"].contains(s.word))
        XCTAssertEqual(s.stageRows.map(\.name), ["Derin", "Çekirdek", "REM", "Uyanık"])
        XCTAssertEqual(en.stageRows.map(\.name), ["Deep", "Core", "REM", "Awake"])
        XCTAssertEqual(s.windows.count, 14)
        XCTAssertNotNil(s.bedtime)
        XCTAssertTrue(s.windowsNote.hasPrefix("Bu gece için yatış aralığın "))
        XCTAssertTrue(s.windows.compactMap { $0 }.allSatisfy { $0.from < $0.to && $0.from >= 0 })
        XCTAssertEqual(s.facts.map(\.label).prefix(2), ["uykuya dalış", "uyanış"])
    }

    func testVitalsLoadAndDaytime() throws {
        let d = try Self.details(.tr)
        XCTAssertEqual(d.vitals.rows.count, 6)
        XCTAssertTrue(d.vitals.rows.allSatisfy { $0.series.points.count == 30 })
        XCTAssertTrue(d.vitals.sentence.hasSuffix("alışılmış aralığında."))
        XCTAssertEqual(d.load.weekWorkouts.count, 7)
        XCTAssertEqual(d.load.weekLabels.last, "Bugün")
        XCTAssertTrue(d.load.weekWorkouts.allSatisfy { (0...1).contains($0) })
        XCTAssertEqual(d.load.weeks.points.count, 8)
        XCTAssertTrue(d.load.workouts.allSatisfy { $0.meta.hasSuffix(" dk") })
        XCTAssertEqual(d.daytime.title, "Gün içi")
        XCTAssertNotNil(d.daytime.chart)
        XCTAssertEqual(d.daytime.month.points.count, 30)
        XCTAssertTrue(d.daytime.footer.hasPrefix("Bu ekran stres ölçmez."))
        XCTAssertEqual(Details.zoneMinutes("-137:60.0|137-150:12.5|150-163:3.0|163-176:0.0|176-:0.0"), [60, 12.5, 3, 0, 0])
        XCTAssertNil(Details.zoneMinutes("-137:0.0"))
    }

    /// What the charts read as under the finger and to VoiceOver.
    func testTipsAndSummaries() throws {
        let d = try Self.details(.tr)
        for row in d.recovery.inputs {
            XCTAssertEqual(row.series.tips?.count, 14)
            XCTAssertNotNil(row.series.summary)
        }
        let hr = try XCTUnwrap(d.recovery.inputs.first { $0.name == "Uyku nabzı" })
        let last = try XCTUnwrap(hr.series.tips?.last ?? nil)
        XCTAssertTrue(last.hasSuffix(" atım/dk"), last)
        XCTAssertTrue(try XCTUnwrap(hr.series.summary).hasPrefix("En düşük "))
        XCTAssertEqual(d.recovery.month.tips?.count, d.recovery.month.points.count)
        XCTAssertTrue(d.recovery.monthSummary?.hasPrefix("Ölçülen ") ?? false)
        XCTAssertEqual(d.recovery.sleepTips?.count, 7)
        let night = try XCTUnwrap(d.recovery.night)
        XCTAssertEqual(night.tips?.count, night.points.count)
        XCTAssertEqual(d.sleep.windowTips?.count, 14)
        XCTAssertEqual(d.sleep.stageTips?.count, d.sleep.stages.count)
        XCTAssertEqual(d.sleep.lanes, ["Uyanık", "REM", "Çekirdek", "Derin"])
        XCTAssertEqual(d.sleep.dialFacts?.map(\.label), ["dalış", "uyanış", "bu gece yatış"])
        XCTAssertTrue(d.sleep.dialLegend?.hasPrefix("içten dışa: ") ?? false)
        XCTAssertNotNil(d.sleep.onset)
        let blocks = try XCTUnwrap(d.sleep.blocks)
        XCTAssertEqual(blocks.count, d.sleep.stageTips?.count)
        XCTAssertTrue(blocks.allSatisfy { 0 <= $0.from && $0.from <= $0.to && $0.to <= 1 })
        XCTAssertTrue(zip(blocks, blocks.dropFirst()).allSatisfy { $0.to <= $1.from + 1e-9 })
        XCTAssertFalse(d.sleep.ticks?.isEmpty ?? true)
        XCTAssertTrue(d.sleep.ticks?.allSatisfy { $0.label.hasSuffix(":00") } ?? false)
        XCTAssertTrue(d.sleep.stagesSummary?.hasPrefix("Uyku evreleri gece boyunca") ?? false)
        XCTAssertTrue(d.sleep.dialCenter?.hasPrefix("SRI ") ?? false)
        XCTAssertNotNil(d.sleep.dialSummary)
        XCTAssertTrue(d.vitals.rows.allSatisfy { $0.series.tips?.count == 30 })
        XCTAssertEqual(d.load.weekTips?.count, 7)
        XCTAssertEqual(d.load.weeks.tips?.count, 8)
        XCTAssertEqual(d.daytime.month.tips?.count, 30)
        // An old board without the new fields still reads.
        let old = #"{"points":[0.5,null],"bandLow":0.2,"bandHigh":0.8,"outside":[false,false]}"#
        let s = try JSONDecoder().decode(Details.Series.self, from: Data(old.utf8))
        XCTAssertNil(s.tips)
    }

    /// The evening before last night and today's load as it built up, from the day's samples.
    func testEveningAndBuildUp() throws {
        let raw = TodayCardsTests.person.raw, p = TodayCardsTests.pipeline
        let s = p.snapshot(on: 199, direction: false)
        let start = raw.firstDay + 199 * 86_400
        let t = Today(s, firstDay: raw.firstDay, updatedAt: start + 16 * 3600, .tr)
        let trends = TrendsPage([], pipeline: p, day: 199, monitor: s.monitor, todayStart: start, .tr)
        let d = Details(p, snapshot: s, today: t, trends: trends, firstDay: raw.firstDay, day: 199, workouts: raw.workouts,
                        stages: nil, night: nil, updatedAt: start + 16 * 3600, samples: raw, .tr)
        let e = try XCTUnwrap(d.recovery.eveningChart)
        do {
            XCTAssertEqual(e.labels.count, 3)
            XCTAssertEqual(e.tips.count, e.points.count)
            XCTAssertTrue(e.points.allSatisfy { 0...1 ~= $0[0] && 0...1 ~= $0[1] })
            XCTAssertTrue(e.sentence.hasPrefix("Uykudan önceki 4 saatte"))
            // The evening as a whole is drawn on the same scale, between the trace's lowest and highest values.
            let level = try XCTUnwrap(e.level)
            let ys = e.points.map { $0[1] }
            XCTAssertTrue((ys.min() ?? 0)...(ys.max() ?? 1) ~= level)
            XCTAssertEqual(e.legend ?? [], ["bu akşam", "15 dakikada bir", "alışılmış akşam"])
        }
        let b = try XCTUnwrap(d.load.buildUp)
        XCTAssertEqual(b.points.count, 16 * 4 + 1)
        XCTAssertEqual(b.now ?? 0, 16.0 / 24, accuracy: 1e-9)
        XCTAssertTrue(zip(b.points, b.points.dropFirst()).allSatisfy { $0[1] <= $1[1] })
        XCTAssertEqual(b.tips.count, b.points.count)
        // Over the whole day the running total ends at the day's load.
        let whole = try XCTUnwrap(Details.buildUp(p, s, raw: raw, todayStart: start, day: 199, until: nil, .tr))
        XCTAssertNil(whole.now)
        XCTAssertEqual(whole.tips.last?.components(separatedBy: " · ").last, s.load.today.map { Format.number($0, .tr) })
        XCTAssertEqual(Format.clockFromTurkish(21 * 3600 + 30 * 60), "21:30’dan")
        XCTAssertEqual(Format.clockFromTurkish(22 * 3600), "22:00’den")
        XCTAssertEqual(Format.clockFromTurkish(21 * 3600 + 45 * 60), "21:45’ten")
        XCTAssertEqual(Format.clockFromTurkish(23 * 3600), "23:00’ten")
        XCTAssertEqual(Format.clockFromTurkish(19 * 3600 + 40 * 60), "19:40’tan")
    }

    func testTrendTips() throws {
        let m = try XCTUnwrap(TrendsPage.metrics(TodayCardsTests.pipeline, day: 199, .tr).first { $0.kind == .sleepHR })
        let p = try XCTUnwrap(m.days.last)
        let tip = m.tip(p, date: "7 Ara", .tr)
        XCTAssertTrue(tip.hasPrefix("7 Ara · "), tip)
        XCTAssertTrue(tip.contains("7 gün ort."), tip)
        XCTAssertTrue(m.spoken(days: 30, .tr).hasPrefix("En düşük "))
        let r = try XCTUnwrap(TrendsPage.metrics(TodayCardsTests.pipeline, day: 199, .en).first { $0.kind == .recovery })
        XCTAssertTrue(r.spoken(days: 30, .en).hasSuffix("measured mornings in the usual range."))
    }

    func testSettingsCoverage() {
        let p = TodayCardsTests.pipeline
        let s = SettingsPage(p, firstDay: TodayCardsTests.person.raw.firstDay, day: 199, .tr)
        XCTAssertEqual(s.nights.count, 91)
        XCTAssertTrue(s.coverage.hasPrefix("91 gecenin "))
        XCTAssertEqual(SettingsPage.Texts(.tr).legend, ["tam", "kısmi", "yok"])
        let early = SettingsPage(p, firstDay: TodayCardsTests.person.raw.firstDay, day: 20, .en)
        XCTAssertEqual(early.nights.prefix(70).filter { $0 != .none }.count, 0)
    }
}

final class StepsGlanceTests: XCTestCase {
    /// 28 days walking 100 steps an hour from 08:00 to 20:00; today 50 an hour so far, read at 14:30.
    func testUsualByThisTimeOfDay() {
        let day: [Double?] = (0..<24).map { (8...20).contains($0) ? 100 : nil }
        let today: [Double?] = (0...14).map { _ in 50 }
        let now = 200 * 86_400 + 14 * 3600 + 30 * 60
        let s = StepsGlance(hours: Array(repeating: day, count: 28).flatMap { $0 } + today, now: now)
        XCTAssertEqual(s.count, 750)
        XCTAssertEqual(s.usualByNow, 650)
        XCTAssertEqual(s.usualDay, 1300)
        XCTAssertEqual(s.week, [1300, 1300, 1300, 1300, 1300, 1300, 750])
        XCTAssertEqual(s.countText(.tr), "750")
        XCTAssertEqual(s.detail(.tr), "bu saate kadar alışılmış 650")
        XCTAssertEqual(s.detail(.en), "usual by now 650")
        XCTAssertEqual(s.dayShare ?? 0, 750 / 1300, accuracy: 1e-9)
        XCTAssertEqual(s.readText(now: now + 600, .tr), "14:30")
        XCTAssertEqual(s.readText(now: now + 86_400, .en), "yesterday 14:30")
        XCTAssertEqual(s.dayLabels(.tr).last, "bugün")
    }

    /// Fewer than seven days with steps: no usual yet, and big counts grouped.
    func testShortHistory() {
        let day: [Double?] = (0..<24).map { $0 == 10 ? 2_000 : nil }
        let s = StepsGlance(hours: Array(repeating: day, count: 5).flatMap { $0 } + [nil, nil, 12_480], now: 50 * 86_400 + 2 * 3600)
        XCTAssertNil(s.usualByNow)
        XCTAssertNil(s.usualDay)
        XCTAssertEqual(s.count, 12_480)
        XCTAssertEqual(s.countText(.tr), "12.480")
        XCTAssertEqual(s.week, [nil, 2000, 2000, 2000, 2000, 2000, 12_480])
        XCTAssertEqual(s.detail(.tr), "alışılmış 7 günde oluşur")
        let copy = try? JSONDecoder().decode(StepsGlance.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(copy, s)
    }
}
