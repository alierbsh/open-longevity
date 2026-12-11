import Engine
import Foundation
import Presentation
import Sync
import XCTest

/// Random histories, nothing like a real person: random counts, times that cluster, overlap and leave gaps, values
/// anywhere inside the sanitizer's bounds, a few outside. Each goes through the whole update and the day pill. A few
/// seeds run with the tests; `FUZZ_SEEDS=200 swift test --filter FuzzTests` runs more.
final class FuzzTests: XCTestCase {
    /// xorshift64*: the same history for the same seed on every machine.
    struct Generator {
        var state: UInt64
        init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
        mutating func next() -> UInt64 {
            state ^= state >> 12; state ^= state << 25; state ^= state >> 27
            return state &* 0x2545_F491_4F6C_DD1D
        }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
        mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
        mutating func double(_ r: ClosedRange<Double>) -> Double { r.lowerBound + unit() * (r.upperBound - r.lowerBound) }
        mutating func chance(_ p: Double) -> Bool { unit() < p }
    }

    static func history(seed: UInt64) -> RawData {
        var g = Generator(seed)
        let days = g.int(1...90)
        let first = 1_767_225_600 + g.int(0...400) * 86_400
        let end = first + days * 86_400
        var r = RawData(firstDay: first, days: days)
        // Times: anywhere, or near a few hot spots so samples pile up.
        let spots = (0..<4).map { _ in g.int((first - 86_400)...end) }
        func time(_ g: inout Generator) -> Int {
            g.chance(0.4) ? spots[g.int(0...3)] + g.int(-7200...7200) : g.int((first - 86_400)...end)
        }
        func value(_ g: inout Generator, _ b: ClosedRange<Double>) -> Double {
            g.chance(0.02) ? [Double.nan, -1, 1e12, 0][g.int(0...3)] : g.double(b)
        }
        for _ in 0..<g.int(0...400) {
            let s = time(&g)
            r.sleep.append(RawData.Segment(start: s, end: s + g.int(0...14 * 3600), stage: RawData.Stage(rawValue: g.int(0...5)) ?? .core,
                                           source: g.int(0...3)))
        }
        for _ in 0..<g.int(0...30_000) {
            r.heartRate.append(RawData.HeartRate(time: time(&g), bpm: value(&g, 30...200), motion: g.int(-1...2)))
        }
        for _ in 0..<g.int(0...600) {
            let s = time(&g)
            r.hrv.append(RawData.HRVWindow(start: s, end: s + g.int(0...600), lnRMSSD: g.chance(0.8) ? value(&g, 1...6) : nil,
                                           hr: g.chance(0.8) ? value(&g, 35...120) : nil, sdnn: g.chance(0.8) ? value(&g, 5...200) : nil))
        }
        let streams: [(WritableKeyPath<RawData, [RawData.Value]>, ClosedRange<Double>)] = [
            (\.respiratory, 8...30), (\.spo2, 0.85...1), (\.wristTemperature, -3...37), (\.restingHeartRate, 35...100),
            (\.vo2Max, 20...70), (\.bodyMass, 40...150)]
        for (k, b) in streams {
            for _ in 0..<g.int(0...300) { r[keyPath: k].append(RawData.Value(time: time(&g), value: value(&g, b))) }
        }
        r.dailySteps = (0..<days).map { _ in g.chance(0.85) ? value(&g, 0...40_000) : nil }
        let kinds = ["running", "walking", "cycling", "traditionalStrengthTraining", "hiit", "yoga", "swimming", "other"]
        for _ in 0..<g.int(0...80) {
            let s = time(&g), length = g.int(0...4 * 3600)
            r.workouts.append(RawData.WorkoutRecord(activity: kinds[g.int(0...7)], start: s, end: s + length,
                                                    minutes: g.chance(0.9) ? value(&g, 0...Double(length) / 60) : nil,
                                                    hrAvg: g.chance(0.8) ? value(&g, 70...180) : nil,
                                                    hrMax: g.chance(0.8) ? value(&g, 90...210) : nil, zones: nil))
        }
        for _ in 0..<g.int(0...4000) {
            let s = time(&g)
            r.intradaySteps.append(RawData.StepRecord(start: s, end: s + g.int(0...3600), value: value(&g, 0...3000)))
        }
        // In the reader's order.
        r.sleep.sort { $0.start < $1.start }
        r.heartRate.sort { $0.time < $1.time }
        r.hrv.sort { $0.start < $1.start }
        for (k, _) in streams { r[keyPath: k].sort { $0.time < $1.time } }
        r.workouts.sort { $0.start < $1.start }
        r.intradaySteps.sort { $0.start < $1.start }
        return r
    }

    /// The everyday path: a ledger from an earlier day, brought forward a few days at a time.
    func testRandomUpdates() async throws {
        let count = ProcessInfo.processInfo.environment["FUZZ_SEEDS"].flatMap { Int($0) } ?? 3
        for seed in 1...UInt64(max(count, 1)) {
            let raw = Self.history(seed: seed &+ 10_000).sanitized()
            var g = Generator(seed)
            let last = raw.days - 1
            let profile = Profile(age: 40, female: seed % 2 == 1)
            var today = max(0, last - g.int(0...20))
            var ledger = try await LedgerSync.start(firstDay: raw.firstDay, today: today, profile: profile) { raw.slice($0, count: today + 1) }
            while today < last {
                today = min(last, today + g.int(1...3))
                let day = today
                if let next = try await LedgerSync.advance(ledger, to: day, profile: profile, fetch: { raw.slice($0, count: day + 1) }) {
                    ledger = next
                } else {
                    ledger = try await LedgerSync.start(firstDay: raw.firstDay, today: day, profile: profile) { raw.slice($0, count: day + 1) }
                }
                let history = History(ledger, profile: profile, today: day)
                let board = Board(history.pipeline, workouts: ledger.workouts, firstDay: ledger.firstDay, day: day, updatedAt: nil,
                                  samples: raw, shifts: 5, .en)
                _ = try JSONEncoder().encode(board)
            }
        }
    }

    func testRandomHistories() async throws {
        let count = ProcessInfo.processInfo.environment["FUZZ_SEEDS"].flatMap { Int($0) } ?? 3
        for seed in 1...UInt64(max(count, 1)) {
            let raw = Self.history(seed: seed).sanitized()
            let today = raw.days - 1
            let profile = Profile(age: [18.0, 30, 55, 80][Int(seed % 4)], female: seed % 2 == 0)
            let ledger = try await LedgerSync.start(firstDay: raw.firstDay, today: today, profile: profile) { raw.slice($0, count: today + 1) }
            let history = History(ledger, profile: profile, today: today)
            let main = today < ledger.nights.count ? ledger.nights[today]?.main : nil
            let board = Board(history.pipeline, workouts: ledger.workouts, firstDay: ledger.firstDay, day: today,
                              updatedAt: ledger.firstDay + today * 86_400 + 9 * 3600,
                              stages: main.map { Nights.stages(raw, of: $0) }, night: main.flatMap { Nights.curve(raw, of: $0) },
                              samples: raw, shifts: 5, seed % 2 == 0 ? .tr : .en)
            _ = try JSONEncoder().encode(board)
            _ = try JSONEncoder().encode(ledger)
            for d in stride(from: today, through: max(history.earliest, today - 6), by: -1) {
                if let e = history.night(of: d) {
                    _ = history.page(d, stages: Nights.stages(raw, of: e), night: Nights.curve(raw, of: e), samples: raw, .en)
                } else {
                    _ = history.page(d, .tr)
                }
            }
        }
    }
}
