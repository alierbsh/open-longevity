import Foundation

/// The day ledger: every night and day computed once from a few days of raw samples and kept;
/// every score recomputed from the records (milliseconds). Raw samples are never stored.
///
/// A day's record needs that day's samples and its neighbours' (the night before, the evening
/// after) plus earlier records as context (the resting anchor, the usual hourly values). Values the
/// whole history decides (label boundary, maximum heart rate, workout thirds, what counts as still)
/// are fixed in `boundary` and `globals`; when they change, the past is not recomputed.
public struct Ledger: Sendable, Codable {
    public struct Night: Sendable, Codable, Equatable {
        public var main: Nights.Episode?
        public var tst24: Double?
        public var nExtra: Int?
        /// The other sleep episodes of this label day (naps, short blocks), for regularity.
        public var extra: [Nights.Episode]
        public var summary: Summaries.Night?
    }

    public struct Day: Sendable, Codable, Equatable {
        public var summary: Summaries.Day?
        public var rest: Daytime.Rest
        /// The resting anchor this record was computed with.
        public var anchor: Double?
        public var part: Daytime.Part
        public var inputs: Healthspan.DailyInputs
        /// Workouts that started this day (maximum heart rate, Trends).
        public var workouts: [RawData.WorkoutRecord]
    }

    /// What the data has shown so far: the globals follow it, from the day it shows up on.
    public struct Seen: Sendable, Codable, Equatable {
        public var heartRate = false
        public var motionFlag = false
        public var steps = false
        public var workouts = false
        public var nights = false
        /// A main-night day carried Health's resting heart rate.
        public var nightRHR = false
    }

    /// What `advance` found about the label boundary.
    public enum Boundary: Sendable, Equatable {
        case kept
        /// The sleep schedule moved by more than an hour: build a new ledger with this boundary from
        /// the whole history (labels of every night change).
        case rebuild(Double)
    }

    /// Days after a changed day whose records use it as context (anchor: 30 days at lag 2;
    /// usual hourly values: 28 days).
    public static let contextDays = 32

    public let firstDay: Int
    public let boundary: Double
    public var globals: Daytime.Globals
    public private(set) var nights: [Night?] = []
    public private(set) var days: [Day?] = []
    /// Episodes labelled before day 0: they can reach into the first day's regularity blocks.
    public private(set) var before: [Nights.Episode] = []
    public private(set) var seen = Seen()
    /// The boundary moves further than this before the ledger asks to be rebuilt (hours).
    public static let boundaryTolerance = 1.0

    public init(firstDay: Int, boundary: Double, globals: Daytime.Globals) {
        self.firstDay = firstDay
        self.boundary = boundary
        self.globals = globals
    }

    /// Recomputes the records of `range` and of the following days up to `today` that use them as
    /// context, then of any earlier day whose anchor moved (the first days of a history, once the
    /// anchor exists). `raw(lo...hi)` returns the samples of calendar days lo through hi, numbered
    /// from `firstDay` (lo can be -1: the evening before the first day; its `days` is not used).
    public mutating func update(_ range: ClosedRange<Int>, today: Int, female: Bool, raw: (ClosedRange<Int>) -> RawData) {
        update(range, today: today, female: female, follow: false, raw: raw)
    }

    mutating func update(_ range: ClosedRange<Int>, today: Int, female: Bool, follow: Bool, raw: (ClosedRange<Int>) -> RawData) {
        if nights.count < today + 1 {
            nights += [Night?](repeating: nil, count: today + 1 - nights.count)
            days += [Day?](repeating: nil, count: today + 1 - days.count)
        }
        var lo = max(range.lowerBound, 0)
        let hi = min(max(range.upperBound, lo) + Self.contextDays, today)
        while true {
            compute(lo...hi, today: today, female: female, follow: follow, raw: raw)
            let a = anchors()
            guard let stale = (0..<lo).first(where: { days[$0] != nil && days[$0]!.anchor != a[$0] }) else { break }
            lo = stale
        }
    }

    func anchors() -> [Double?] {
        Daytime.anchor(rhrApple: days.map { $0?.rest.rhrApple }, sedP10: days.map { $0?.rest.sedP10 },
                       sedCount: days.map { $0?.rest.sedCount }, hrMean: nights.map { $0?.summary?.hrMean })
    }

    private mutating func compute(_ range: ClosedRange<Int>, today: Int, female: Bool, follow: Bool,
                                  raw: (ClosedRange<Int>) -> RawData) {
        var r = raw((range.lowerBound - 1)...(range.upperBound + 1))
        precondition(r.firstDay == firstDay, "raw data must be numbered from the ledger's first day")
        r.days = today + 1
        let n = Nights.build(r, boundary: boundary)
        let nt = Summaries.nights(r, n), dt = Summaries.days(r, n)
        if follow {
            seen.heartRate = seen.heartRate || !r.heartRate.isEmpty
            seen.motionFlag = seen.motionFlag || r.heartRate.contains { $0.motion == 1 }
            seen.steps = seen.steps || !r.intradaySteps.isEmpty
            seen.workouts = seen.workouts || !r.workouts.isEmpty
            seen.nights = seen.nights || range.contains { n.main[$0] != nil }
            seen.nightRHR = seen.nightRHR || range.contains { dt[$0]?.rhrApple != nil }
            globals.hasFlag = seen.motionFlag
            globals.hasSteps = seen.steps && seen.heartRate
            globals.anyHeartRate = seen.heartRate
            globals.anyWorkouts = seen.workouts
            globals.noNights = !seen.nights
            globals.calendarRHR = !seen.nightRHR
        }
        for d in range {
            nights[d] = Night(main: n.main[d], tst24: n.tst24[d], nExtra: n.nExtra[d],
                              extra: n.extra.filter { $0.label == d }, summary: nt[d])
        }
        if range.lowerBound == 0 { before = n.extra.filter { $0.label < 0 } }
        let only = Set(range)
        // Today is still going: its waking day runs to the latest sample until tonight's onset is known.
        let s = Daytime.Samples(r, nights: n, globals: globals, openEnd: true)
        let rests = Daytime.rests(r, samples: s, dayTable: dt, globals: globals, only: only)
        for d in range {
            let old = days[d]
            days[d] = Day(summary: dt[d], rest: rests[d]!, anchor: old?.anchor, part: old?.part ?? Self.emptyPart,
                          inputs: old?.inputs ?? Self.emptyInputs,
                          workouts: r.workouts.filter { r.day(of: $0.start) == d })
        }
        let anchor = anchors()
        let parts = Daytime.parts(r, samples: s, nights: n, globals: globals, anchor: anchor, history: days.map { $0?.part },
                                  days: Array(range), female: female)
        var restingHR = days.map { $0?.part.restingHR }
        for d in range { restingHR[d] = parts[d]?.restingHR }
        let inputs = Healthspan.dailyCore(r, sleepMinutes: n.main.map { $0?.tst }, anchor: anchor, hrMax: globals.hrMax,
                                          dayRHR: restingHR, anyWorkouts: globals.anyWorkouts,
                                          anyHeartRate: globals.anyHeartRate, only: only)
        for d in range {
            days[d]!.anchor = anchor[d]
            days[d]!.part = parts[d]!
            days[d]!.inputs = inputs[d]!
        }
    }

    static let emptyPart = Daytime.Part(load: nil, workoutLoads: [], restingHR: nil, hourMedians: [Double?](repeating: nil, count: 24),
                                        squaredResidual: nil, stripEpisodes: nil, evening: nil)
    static let emptyInputs = Healthspan.DailyInputs(steps: nil, mpa: nil, vpa: nil, strength: nil, sleepHours: nil, onsetSD7: nil,
                                                    rhr: nil, vo2: nil, kg: nil, valid: false)
}

extension Ledger {
    /// A new ledger for the app. The label boundary comes from the whole sleep history (cheap to
    /// read); everything else starts from the formula and follows the data as it arrives.
    public init(firstDay: Int, sleep: [RawData.Segment], age: Double) {
        var r = RawData(firstDay: firstDay, days: 1)
        r.sleep = sleep
        self.init(firstDay: firstDay, boundary: Nights.build(r).boundary, age: age)
    }

    /// A new ledger with a given label boundary: the rebuild `advance` asks for when the sleep schedule moved.
    public init(firstDay: Int, boundary: Double, age: Double) {
        self.init(firstDay: firstDay, boundary: boundary, globals: Daytime.Globals(
            hrMax: Load.maxHeartRateTanaka(age: age), hrMaxObserved: false, hasFlag: false, hasSteps: false,
            gridOrigin: firstDay, tercileEdges: nil, banMedian: nil, noNights: true, calendarRHR: true,
            anyHeartRate: false, anyWorkouts: false))
    }

    /// The last day with a record (nil for a new ledger).
    public var lastFilledDay: Int? { days.lastIndex { $0 != nil } }

    /// The app's step: fills every day from the first unfilled one to `today` (yesterday is always
    /// redone: its evening and the night after were not known yet). Before each day the globals
    /// follow what the data has shown so far; the past keeps what it was computed with.
    @discardableResult
    public mutating func advance(to today: Int, age: Double, female: Bool, raw: (ClosedRange<Int>) -> RawData) -> Boundary {
        let from = days.lastIndex { $0 != nil }.map { Swift.min($0 + 1, today) } ?? 0
        guard from <= today else { return .kept }
        for d in from...today {
            update(Swift.max(d - 1, 0)...d, today: d, female: female, follow: true, raw: raw)
            refresh(age: age)
        }
        let b = sleepBoundary()
        let gap = abs(Stats.mod(b - boundary + 12, 24) - 12)
        return gap > Self.boundaryTolerance ? .rebuild(b) : .kept
    }

    /// Maximum heart rate and workout thirds from every workout so far.
    mutating func refresh(age: Double) {
        let m = Load.maxHeartRate(formula: Load.maxHeartRateTanaka(age: age), sessionPeaks: days.flatMap { $0?.workouts.compactMap(\.hrMax) ?? [] })
        globals.hrMax = m.value
        globals.hrMaxObserved = m.observed
        (globals.tercileEdges, globals.banMedian) = Daytime.tercileEdges(days.flatMap { $0?.part.workoutLoads ?? [] })
    }

    /// Every workout kept in the ledger (for Trends: `Effects.Inputs(pipeline, workouts:firstDay:)`).
    public var workouts: [RawData.WorkoutRecord] { days.flatMap { $0?.workouts ?? [] } }

    /// The label boundary the stored nights point to now.
    func sleepBoundary() -> Double {
        let episodes = (before + nights.flatMap { n in (n?.main.map { [$0] } ?? []) + (n?.extra ?? []) })
        return Nights.boundary(episodes.map { Nights.Raw(onset: $0.onset, wake: $0.wake, tst: $0.tst, staged: $0.staged, source: $0.source) })
    }

    /// Saves the ledger; on the phone readable only while it is unlocked (like Health itself).
    public func save(to url: URL) throws {
        let data = try JSONEncoder().encode(self)
        #if os(iOS) || os(watchOS) || os(visionOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    public static func load(from url: URL) throws -> Ledger {
        try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
    }
}

extension RawData {
    /// The samples of calendar days `range` (numbered from `firstDay`; may start at -1), with the
    /// numbering of a ledger that runs to day `count - 1`. Workouts overlapping the range are kept whole.
    public func slice(_ range: ClosedRange<Int>, count: Int) -> RawData {
        let t0 = firstDay + range.lowerBound * 86_400, t1 = firstDay + (range.upperBound + 1) * 86_400
        let inside = { (t: Int) in t >= t0 && t < t1 }
        var r = RawData(firstDay: firstDay, days: count)
        r.sleep = sleep.filter { inside($0.start) }
        r.heartRate = heartRate.filter { inside($0.time) }
        r.hrv = hrv.filter { inside($0.start) }
        r.respiratory = respiratory.filter { inside($0.time) }
        r.spo2 = spo2.filter { inside($0.time) }
        r.wristTemperature = wristTemperature.filter { inside($0.time) }
        r.restingHeartRate = restingHeartRate.filter { inside($0.time) }
        r.vo2Max = vo2Max.filter { inside($0.time) }
        r.bodyMass = bodyMass.filter { inside($0.time) }
        r.dailySteps = (0..<count).map { d in range.contains(d) && d < dailySteps.count ? dailySteps[d] : nil }
        r.workouts = workouts.filter { $0.end >= t0 && $0.start < t1 }
        r.intradaySteps = intradaySteps.filter { inside($0.start) }
        return r
    }
}

extension Pipeline {
    /// Every score from the ledger's records.
    public init(_ ledger: Ledger, age: Double, female: Bool, earliest: Int? = nil) {
        self.age = age
        self.female = female
        let main = ledger.nights.map { $0?.main }
        var allMain: [Int: Nights.Episode] = [:]
        for (d, e) in main.enumerated() { if let e { allMain[d] = e } }
        let extra = (ledger.before + ledger.nights.flatMap { $0?.extra ?? [] }).sorted { $0.onset < $1.onset }
        let n = Nights.Result(main: main, tst24: ledger.nights.map { $0?.tst24 }, nExtra: ledger.nights.map { $0?.nExtra },
                              extra: extra, allMain: allMain, boundary: ledger.boundary)
        nights = n
        let nt = ledger.nights.map { $0?.summary }, dt = ledger.days.map { $0?.summary }
        nightTable = nt
        dayTable = dt
        recovery = Recovery.days(nt.map { t in
            Recovery.Night(sleepHR: t?.hrTrim, resp: t?.resp, wtemp: t?.wtemp, lnRMSSD: t?.lnNorm, hrvWindows: t?.hrvValid ?? 0)
        }, earliest: earliest)
        sleep = Sleep.days(main.indices.map { d in
            guard let e = main[d] else { return Sleep.Night(onset: nil, wake: nil, tst: nil, tst24: n.tst24[d], awake: nil, span: nil) }
            return Sleep.Night(onset: e.onset, wake: e.wake, tst: e.tst, tst24: n.tst24[d], awake: e.awake, span: e.span)
        }, firstDay: ledger.firstDay, boundaryHour: ledger.boundary, extra: extra.map { Sleep.Episode(onset: $0.onset, wake: $0.wake) })
        let day = Daytime.finish(rests: ledger.days.map { $0?.rest }, anchor: ledger.days.map { $0?.anchor },
                                 parts: ledger.days.map { $0?.part }, globals: ledger.globals, earliest: earliest)
        daytime = day
        monitor = Monitor.days([.sleepHR: nt.map { $0?.hrTrim }, .resp: nt.map { $0?.resp }, .wtemp: nt.map { $0?.wtemp },
                                .spo2: nt.map { $0?.spo2 }, .hrv: nt.map { $0?.lnNorm }, .dayRHR: day.dayRHR],
                               count: ledger.days.count, earliest: earliest)
        healthspanDaily = Healthspan.withOnsetSpread(ledger.days.map { $0?.inputs ?? Ledger.emptyInputs },
                                                     onsets: main.map { $0?.onset }, boundary: ledger.boundary)
    }
}
