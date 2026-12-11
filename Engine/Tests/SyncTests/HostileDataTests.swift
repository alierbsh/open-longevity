import Engine
import Foundation
import Presentation
import Sync
import SyntheticHealth
import XCTest

/// Any app the person allows can write to Health, and a beat series can make a logarithm of zero. Whatever comes
/// in, an update must not stop the app: hostile values and times go through the whole stack an update runs
/// (ledger, board in both languages, earlier days' pages with their nights, the steps widget) without a trap.
final class HostileDataTests: XCTestCase {
    static let person = SyntheticHealth(days: 120, seed: 3)

    /// What the app runs on an update (the reader hands over sanitized samples), then on the day pill for the last
    /// three weeks.
    func update(_ hostile: RawData) async throws {
        let raw = hostile.sanitized()
        let today = raw.days - 1
        let profile = Profile(age: 30, female: false)
        let ledger = try await LedgerSync.start(firstDay: raw.firstDay, today: today, profile: profile) { range in
            raw.slice(range, count: today + 1)
        }
        let history = History(ledger, profile: profile, today: today)
        let main = today < ledger.nights.count ? ledger.nights[today]?.main : nil
        for lang in [Language.en, .tr] {
            let board = Board(history.pipeline, workouts: ledger.workouts, firstDay: ledger.firstDay, day: today,
                              updatedAt: ledger.firstDay + today * 86_400 + 8 * 3600,
                              stages: main.map { Nights.stages(raw, of: $0) }, night: main.flatMap { Nights.curve(raw, of: $0) },
                              samples: raw, shifts: 20, lang)
            let data = try JSONEncoder().encode(board)
            _ = try JSONDecoder().decode(Board.self, from: data)
            _ = try JSONEncoder().encode(board.glance)
            for d in stride(from: today, through: max(history.earliest, today - 20), by: -1) {
                _ = history.page(d, lang)
                if let e = history.night(of: d) {
                    _ = history.page(d, stages: Nights.stages(raw, of: e), night: Nights.curve(raw, of: e), samples: raw, lang)
                }
            }
        }
    }

    /// Every `n`th sample of every stream gets `value`.
    static func spoil(_ raw: RawData, every n: Int, with value: Double) -> RawData {
        var r = raw
        for i in stride(from: 0, to: r.heartRate.count, by: n) { r.heartRate[i].bpm = value }
        for i in stride(from: 0, to: r.hrv.count, by: n) {
            r.hrv[i].lnRMSSD = value; r.hrv[i].hr = value; r.hrv[i].sdnn = value
        }
        let streams: [WritableKeyPath<RawData, [RawData.Value]>] = [\.respiratory, \.spo2, \.wristTemperature, \.restingHeartRate,
                                                                   \.vo2Max, \.bodyMass]
        for k in streams {
            for i in stride(from: 0, to: r[keyPath: k].count, by: n) { r[keyPath: k][i].value = value }
        }
        for i in stride(from: 0, to: r.dailySteps.count, by: n) { r.dailySteps[i] = value }
        for i in stride(from: 0, to: r.intradaySteps.count, by: n) { r.intradaySteps[i].value = value }
        for i in stride(from: 0, to: r.workouts.count, by: max(n / 10, 1)) {
            r.workouts[i].minutes = value; r.workouts[i].hrAvg = value; r.workouts[i].hrMax = value
        }
        return r
    }

    func testExtremeNumbers() async throws {
        for value in [0, -1e9, 1e-9, 1e300] {
            try await update(Self.spoil(Self.person.raw, every: 7, with: value))
        }
    }

    func testEverythingExtreme() async throws {
        for value in [0, -1, 1e9] {
            try await update(Self.spoil(Self.person.raw, every: 1, with: value))
        }
    }

    func testNotANumber() async throws {
        for value in [Double.nan, .infinity, -.infinity] {
            try await update(Self.spoil(Self.person.raw, every: 5, with: value))
        }
    }

    /// Samples long before and after the history, backwards, empty, and one sleep and one workout lasting years.
    func testTimes() async throws {
        var r = Self.person.raw
        let f = r.firstDay, end = f + r.days * 86_400, year = 365 * 86_400
        r.heartRate.insert(RawData.HeartRate(time: f - 50 * year, bpm: 60, motion: 1), at: 0)
        r.heartRate.append(RawData.HeartRate(time: end + 50 * year, bpm: 60, motion: 1))
        r.hrv.insert(RawData.HRVWindow(start: f - 50 * year, end: f + 50 * year, lnRMSSD: 3, hr: 60, sdnn: 40), at: 0)
        r.hrv.append(RawData.HRVWindow(start: end - 3600, end: end - 7200, lnRMSSD: 3, hr: 60, sdnn: 40))
        r.sleep.append(RawData.Segment(start: f - 10 * year, end: end + 10 * year, stage: .core, source: 0))
        r.sleep.append(RawData.Segment(start: end - 3 * 3600, end: end - 5 * 3600, stage: .deep, source: 0))
        r.sleep.append(RawData.Segment(start: end - 3 * 3600, end: end - 3 * 3600, stage: .rem, source: 0))
        r.sleep.sort { $0.start < $1.start }
        r.workouts.append(RawData.WorkoutRecord(activity: "running", start: f - 5 * year, end: end + 5 * year, minutes: 1e7,
                                                hrAvg: 150, hrMax: 190, zones: nil))
        r.workouts.append(RawData.WorkoutRecord(activity: "", start: end - 3600, end: end - 7200, minutes: -60,
                                                hrAvg: nil, hrMax: nil, zones: "x|:|-:|1-2-3:a|137-:-5"))
        r.workouts.sort { $0.start < $1.start }
        r.intradaySteps.append(RawData.StepRecord(start: f - 10 * year, end: end + 10 * year, value: 1e9))
        r.intradaySteps.append(RawData.StepRecord(start: end - 60, end: end - 120, value: 100))
        r.intradaySteps.sort { $0.start < $1.start }
        for k in [\RawData.respiratory, \.spo2, \.wristTemperature, \.restingHeartRate, \.vo2Max, \.bodyMass] {
            r[keyPath: k].insert(RawData.Value(time: f - 50 * year, value: 1), at: 0)
            r[keyPath: k].append(RawData.Value(time: end + 50 * year, value: 1))
        }
        try await update(r)
    }

    /// The same moment many times over, from many sources, in every stage.
    func testCrowds() async throws {
        var r = Self.person.raw
        let night = r.firstDay + (r.days - 1) * 86_400 - 2 * 3600
        for i in 0..<2000 {
            r.heartRate.append(RawData.HeartRate(time: night + i % 3, bpm: Double(40 + i % 120), motion: i % 4 - 1))
        }
        r.heartRate.sort { $0.time < $1.time }
        for i in 0..<600 {
            let stage = RawData.Stage(rawValue: i % 6) ?? .core
            r.sleep.append(RawData.Segment(start: night + i * 30, end: night + i * 30 + 3600, stage: stage, source: i % 9))
        }
        r.sleep.sort { $0.start < $1.start }
        try await update(r)
    }

    /// Values that pass the bounds but never move: a spread of zero must not divide anything into a crash.
    func testConstantValues() async throws {
        var r = Self.person.raw
        for i in r.heartRate.indices { r.heartRate[i].bpm = 60 }
        for i in r.hrv.indices { r.hrv[i].lnRMSSD = 3.5; r.hrv[i].hr = 60; r.hrv[i].sdnn = 40 }
        for k in [\RawData.respiratory, \.spo2, \.wristTemperature, \.restingHeartRate, \.vo2Max, \.bodyMass] {
            let v: Double = k == \RawData.spo2 ? 0.97 : k == \RawData.wristTemperature ? 35 : k == \RawData.bodyMass ? 80 : 40
            for i in r[keyPath: k].indices { r[keyPath: k][i].value = v }
        }
        for i in r.dailySteps.indices { r.dailySteps[i] = 8000 }
        for i in r.workouts.indices { r.workouts[i].hrAvg = 120; r.workouts[i].hrMax = 120; r.workouts[i].minutes = 30 }
        try await update(r)
    }

    /// Every stream at the edges of what the sanitizer lets through, low and high in turn.
    func testBounds() async throws {
        var r = Self.person.raw
        func edge(_ i: Int, _ b: ClosedRange<Double>) -> Double { i % 2 == 0 ? b.lowerBound : b.upperBound }
        for i in r.heartRate.indices { r.heartRate[i].bpm = edge(i, RawData.heartRateBounds) }
        for i in r.hrv.indices {
            r.hrv[i].lnRMSSD = edge(i, RawData.lnRMSSDBounds); r.hrv[i].hr = edge(i + 1, RawData.heartRateBounds)
            r.hrv[i].sdnn = edge(i, RawData.sdnnBounds)
        }
        let streams: [(WritableKeyPath<RawData, [RawData.Value]>, ClosedRange<Double>)] = [
            (\.respiratory, RawData.respiratoryBounds), (\.spo2, RawData.spo2Bounds), (\.wristTemperature, RawData.wristTemperatureBounds),
            (\.restingHeartRate, RawData.heartRateBounds), (\.vo2Max, RawData.vo2MaxBounds), (\.bodyMass, RawData.bodyMassBounds)]
        for (k, b) in streams {
            for i in r[keyPath: k].indices { r[keyPath: k][i].value = edge(i, b) }
        }
        for i in r.dailySteps.indices { r.dailySteps[i] = edge(i, RawData.dailyStepsBounds) }
        for i in r.intradaySteps.indices { r.intradaySteps[i].value = edge(i, RawData.stepRecordBounds) }
        for i in r.workouts.indices {
            r.workouts[i].minutes = edge(i, 0...Double(RawData.longestSpan / 60))
            r.workouts[i].hrAvg = edge(i, RawData.heartRateBounds); r.workouts[i].hrMax = edge(i + 1, RawData.heartRateBounds)
        }
        try await update(r)
    }

    /// The sanitizer keeps real samples and drops what cannot be a measurement.
    func testSanitizer() {
        let raw = Self.person.raw
        let clean = raw.sanitized()
        XCTAssertEqual(clean.heartRate.count, raw.heartRate.count, "the synthetic person is all real")
        XCTAssertEqual(clean.hrv.compactMap(\.lnRMSSD).count, raw.hrv.compactMap(\.lnRMSSD).count)
        XCTAssertEqual(clean.sleep.count, raw.sleep.count)
        XCTAssertEqual(clean.workouts, raw.workouts)
        let spoiled = Self.spoil(raw, every: 1, with: .nan).sanitized()
        XCTAssertTrue(spoiled.heartRate.isEmpty && spoiled.respiratory.isEmpty && spoiled.bodyMass.isEmpty)
        XCTAssertTrue(spoiled.hrv.allSatisfy { $0.lnRMSSD == nil && $0.hr == nil && $0.sdnn == nil })
        XCTAssertTrue(spoiled.dailySteps.allSatisfy { $0 == nil })
        XCTAssertTrue(spoiled.workouts.allSatisfy { $0.minutes == nil && $0.hrAvg == nil })
        var backwards = RawData(firstDay: 0, days: 1)
        backwards.sleep = [RawData.Segment(start: 100, end: 50, stage: .core, source: 0),
                           RawData.Segment(start: 0, end: 3 * 86_400, stage: .core, source: 0)]
        XCTAssertTrue(backwards.sanitized().sleep.isEmpty)
        // A perfectly even beat series has no variability to take a logarithm of.
        let even = (0..<60).map { BeatSeries.Beat(time: Double($0), precededByGap: false) }
        XCTAssertNil(BeatSeries.window(start: 0, end: 60, sdnn: 0, beats: even).lnRMSSD)
    }

    func testFormatNeverTraps() {
        for x in [Double.nan, .infinity, -.infinity, 1e300, -1e300, 9.9e15] {
            for lang in [Language.en, .tr] {
                XCTAssertEqual(Format.number(x, lang), Format.missing)
                XCTAssertEqual(Format.number(x, decimals: 2, signed: true, lang), Format.missing)
                XCTAssertEqual(Format.duration(minutes: x, lang), Format.missing)
            }
            XCTAssertEqual(Format.hoursMinutes(x), Format.missing)
        }
        XCTAssertEqual(Format.number(12_345.678, decimals: 1, .en), "12,345.7")
        XCTAssertEqual(Format.number(-0.04, decimals: 1, .tr), "0,0")
    }

    /// Short histories: today only, and two days.
    func testShortHistories() async throws {
        for days in [1, 2, 3] {
            try await update(SyntheticHealth(days: days, seed: 5).raw)
        }
    }

    /// The steps widget's own reading: odd hours from Health, an odd clock.
    func testStepsWidget() {
        let hostile: [[Double?]] = [[], [nil], [.nan], [-5, .infinity, 1e300], Array(repeating: -1, count: 700),
                                    Array(repeating: nil, count: 30 * 24), (0..<(40 * 24)).map { Double($0 % 7) * 1e12 }]
        for hours in hostile {
            for now in [0, -1, 86_399, 86_400 * 20_000 + 43_200, -86_400 * 3 + 5] {
                let s = StepsGlance(hours: hours, now: now)
                for lang in [Language.en, .tr] {
                    _ = s.countText(lang); _ = s.detail(lang); _ = s.shortDetail(lang); _ = s.dayShare
                    _ = s.readText(now: now, lang); _ = s.dayLabels(lang); _ = s.isToday(now: now)
                }
                _ = try? JSONEncoder().encode(s)
            }
        }
    }
}
