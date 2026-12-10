/// Raw streams as the HealthKit layer hands them to the engine. Times are local wall-clock seconds
/// (seconds since 1970-01-01 00:00 as if local time were UTC). `firstDay` is the local midnight of
/// the first calendar day; day `i` starts at `firstDay + i * 86_400`.
public struct RawData: Sendable {
    public enum Stage: Int, Sendable, Codable {
        case inBed = 0, awake, core, deep, rem, unspecified

        public var asleep: Bool { rawValue >= Stage.core.rawValue }
    }

    public struct Segment: Sendable {
        public var start, end: Int
        public var stage: Stage
        public var source: Int

        public init(start: Int, end: Int, stage: Stage, source: Int) {
            self.start = start; self.end = end; self.stage = stage; self.source = source
        }
    }

    public struct HeartRate: Sendable {
        public var time: Int
        public var bpm: Double
        /// Motion context of the sample: 1 = still (sedentary), 0 or 2 = other, -1 = unknown.
        public var motion: Int

        public init(time: Int, bpm: Double, motion: Int) {
            self.time = time; self.bpm = bpm; self.motion = motion
        }
    }

    /// One HRV window: Apple's SDNN window with RMSSD recomputed from its beat series.
    public struct HRVWindow: Sendable {
        public var start, end: Int
        public var lnRMSSD, hr, sdnn: Double?

        public init(start: Int, end: Int, lnRMSSD: Double?, hr: Double?, sdnn: Double?) {
            self.start = start; self.end = end; self.lnRMSSD = lnRMSSD; self.hr = hr; self.sdnn = sdnn
        }
    }

    public struct Value: Sendable {
        public var time: Int
        public var value: Double

        public init(time: Int, value: Double) {
            self.time = time; self.value = value
        }
    }

    public struct WorkoutRecord: Sendable, Codable, Equatable {
        public var activity: String
        public var start, end: Int
        public var minutes, hrAvg, hrMax: Double?
        /// Minutes per heart-rate zone as written by the watch, e.g. "-137:60.0|137-150:0.0|...".
        public var zones: String?

        public init(activity: String, start: Int, end: Int, minutes: Double?, hrAvg: Double?, hrMax: Double?, zones: String?) {
            self.activity = activity; self.start = start; self.end = end; self.minutes = minutes
            self.hrAvg = hrAvg; self.hrMax = hrMax; self.zones = zones
        }
    }

    public struct StepRecord: Sendable {
        public var start, end: Int
        public var value: Double

        public init(start: Int, end: Int, value: Double) {
            self.start = start; self.end = end; self.value = value
        }
    }

    public var firstDay: Int
    public var days: Int
    public var sleep: [Segment] = []
    /// Sorted by time.
    public var heartRate: [HeartRate] = []
    /// Sorted by start.
    public var hrv: [HRVWindow] = []
    public var respiratory: [Value] = []
    public var spo2: [Value] = []
    public var wristTemperature: [Value] = []
    public var restingHeartRate: [Value] = []
    public var vo2Max: [Value] = []
    /// All sources: weight comes from a scale or the person, not the watch.
    public var bodyMass: [Value] = []
    /// Steps per calendar day.
    public var dailySteps: [Double?] = []
    public var workouts: [WorkoutRecord] = []
    public var intradaySteps: [StepRecord] = []

    public init(firstDay: Int, days: Int) {
        self.firstDay = firstDay
        self.days = days
    }

    /// Calendar day index of a time (may fall outside 0..<days).
    public func day(of t: Int) -> Int {
        Stats.floorDiv(t - firstDay, 86_400)
    }
}

/// Binary searches over sorted arrays, matching NumPy's searchsorted.
enum Search {
    /// First index with a[i] >= x ("left") or a[i] > x ("right").
    static func sorted<T: Comparable>(_ a: [T], _ x: T, right: Bool = false) -> Int {
        var lo = 0, hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if right ? a[mid] <= x : a[mid] < x { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}
