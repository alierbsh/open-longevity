import Foundation
import XCTest
@testable import Engine

/// End-to-end fixtures: synthetic raw streams and the Python Engine's per-day tables.
struct EngineFixture: Decodable {
    struct Series: Decodable { let t: [Int]; let v: [Double] }
    struct Segments: Decodable { let start, end, stage, src: [Int] }
    struct HR: Decodable { let t: [Int]; let bpm: [Double]; let motion: [Int] }
    struct HRV: Decodable { let t, tEnd: [Int]; let ln, hr, sdnn: [Double?] }
    struct Workouts: Decodable {
        let activity: [String]
        let t0, t1: [Int]
        let minutes, hrAvg, hrMax: [Double?]
        let zones: [String?]
    }
    struct Steps: Decodable { let start, end: [Int]; let v: [Double?] }
    struct Input: Decodable {
        let firstDay, days: Int
        let age: Double
        let female: Bool
        let seg: Segments
        let hr: HR
        let hrv: HRV
        let steps: [Double?]
        let workouts: Workouts
        let isteps: Steps
        let resp, spo2, wtemp, rhr, vo2, kg: Series
    }
    struct Extra: Decodable { let onset, wake: [Int?] }
    struct HS: Decodable {
        let day: Int
        let state: String
        let value, lo, hi: Double?
        let history_days: Int
        let window_days: Int?
        let missing: [String]?
        let contributions: [String: Double?]?
    }
    struct Expected: Decodable {
        let boundary, hrmax: Double
        let stillKind: String
        let extra: Extra
        let healthspan: [HS]
        let columns: [String: Column]

        enum Keys: String, CodingKey { case boundary, hrmax, stillKind, extra, healthspan }
        struct AnyKey: CodingKey {
            var stringValue: String; var intValue: Int? { nil }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            boundary = try c.decode(Double.self, forKey: .boundary)
            hrmax = try c.decode(Double.self, forKey: .hrmax)
            stillKind = try c.decode(String.self, forKey: .stillKind)
            extra = try c.decode(Extra.self, forKey: .extra)
            healthspan = try c.decode([HS].self, forKey: .healthspan)
            let all = try decoder.container(keyedBy: AnyKey.self)
            var cols: [String: Column] = [:]
            for key in all.allKeys where key.stringValue.contains(".") || key.stringValue == "anchor" {
                cols[key.stringValue] = try all.decode(Column.self, forKey: key)
            }
            columns = cols
        }
    }
    enum Column: Decodable {
        case numbers([Double?]), strings([String?]), bools([Bool?])
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode([Double?].self) { self = .numbers(v); return }
            if let v = try? c.decode([Bool?].self) { self = .bools(v); return }
            self = .strings(try c.decode([String?].self))
        }
        var numbers: [Double?] {
            switch self {
            case let .numbers(v): return v
            case let .bools(v): return v.map { $0.map { $0 ? 1 : 0 } }
            case .strings: return []
            }
        }
        var strings: [String?] { if case let .strings(v) = self { return v }; return [] }
    }

    let name: String
    let input: Input
    let expected: Expected

    static func load(_ name: String) throws -> EngineFixture {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "engine_\(name)", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(EngineFixture.self, from: Data(contentsOf: url))
    }

    func column(_ key: String) -> [Double?] { expected.columns[key]!.numbers }
    func strings(_ key: String) -> [String?] { expected.columns[key]!.strings }

    var raw: RawData {
        let i = input
        var r = RawData(firstDay: i.firstDay, days: i.days)
        r.sleep = i.seg.start.indices.map {
            RawData.Segment(start: i.seg.start[$0], end: i.seg.end[$0], stage: RawData.Stage(rawValue: i.seg.stage[$0])!, source: i.seg.src[$0])
        }
        r.heartRate = i.hr.t.indices.map { RawData.HeartRate(time: i.hr.t[$0], bpm: i.hr.bpm[$0], motion: i.hr.motion[$0]) }
        r.hrv = i.hrv.t.indices.map {
            RawData.HRVWindow(start: i.hrv.t[$0], end: i.hrv.tEnd[$0], lnRMSSD: i.hrv.ln[$0], hr: i.hrv.hr[$0], sdnn: i.hrv.sdnn[$0])
        }
        func values(_ s: Series) -> [RawData.Value] { s.t.indices.map { RawData.Value(time: s.t[$0], value: s.v[$0]) } }
        r.respiratory = values(i.resp); r.spo2 = values(i.spo2); r.wristTemperature = values(i.wtemp)
        r.restingHeartRate = values(i.rhr); r.vo2Max = values(i.vo2); r.bodyMass = values(i.kg)
        r.dailySteps = i.steps
        r.workouts = i.workouts.t0.indices.map {
            RawData.WorkoutRecord(activity: i.workouts.activity[$0], start: i.workouts.t0[$0], end: i.workouts.t1[$0],
                                  minutes: i.workouts.minutes[$0], hrAvg: i.workouts.hrAvg[$0], hrMax: i.workouts.hrMax[$0],
                                  zones: i.workouts.zones[$0])
        }
        r.intradaySteps = i.isteps.start.indices.compactMap { k in
            i.isteps.v[k].map { RawData.StepRecord(start: i.isteps.start[k], end: i.isteps.end[k], value: $0) }
        }
        return r
    }
}

func assertClose(_ a: Double?, _ b: Double?, _ what: String, tolerance: Double = 1e-9,
                 file: StaticString = #filePath, line: UInt = #line) {
    switch (a, b) {
    case (nil, nil): return
    case let (x?, y?): XCTAssertEqual(x, y, accuracy: tolerance * max(1, abs(y)), what, file: file, line: line)
    default: XCTFail("\(what): swift \(String(describing: a)) python \(String(describing: b))", file: file, line: line)
    }
}
