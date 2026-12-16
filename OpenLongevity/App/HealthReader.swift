import Engine
import Foundation
import HealthKit
import OSLog
import Sync

/// Reads Health into the engine's raw streams for a range of calendar days, on the engine's clock
/// (`LocalTime`). Ways of reading follow research/10 and the probe of 10 December 2026: heart rate point by
/// point (5 seconds apart inside workouts), RMSSD from each HRV sample's beat series, steps per day from a
/// statistics query (Health merges the sources), workouts whole.
final class HealthReader: @unchecked Sendable {
    let store = HKHealthStore()

    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.heartRate), HKQuantityType(.heartRateVariabilitySDNN), HKSeriesType.heartbeat(),
        HKQuantityType(.restingHeartRate), HKQuantityType(.respiratoryRate), HKQuantityType(.oxygenSaturation),
        HKQuantityType(.appleSleepingWristTemperature), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(),
        HKQuantityType(.stepCount), HKQuantityType(.vo2Max), HKQuantityType(.bodyMass),
        HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)
    ]

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    /// Age and sex as Health has them; nil where it has none or reading them was declined.
    func profile(now: Date = Date()) -> (age: Double?, female: Bool?) {
        var age: Double?
        if let parts = try? store.dateOfBirthComponents(), let birth = Calendar.current.date(from: parts) {
            let years: Double = now.timeIntervalSince(birth) / (365.2425 * 86_400)
            // A birth date that cannot be right (in the future, centuries ago) counts as none.
            if years.isFinite, years >= 0, years <= 130 { age = years }
        }
        var female: Bool?
        if let sex = try? store.biologicalSex().biologicalSex, sex != .notSet {
            female = sex == .female
        }
        return (age, female)
    }

    /// Months read at the same time. Health answers each query slowly but can work on several at once.
    static let parallelMonths = 3
    /// Beat-series queries in flight at once inside a month.
    static let parallelBeatSeries = 6
    private let log = Logger(subsystem: "io.github.alierbsh.openlongevity", category: "health")

    /// Calendar days `days` of a history whose day 0 starts at `firstDay`, numbered for a ledger of `count` days.
    /// Read a month at a time, a few months at once; `progress` gets the share of months done (0...1).
    func raw(_ days: ClosedRange<Int>, firstDay: Int, count: Int,
             progress: (@Sendable (Double) -> Void)? = nil) async throws -> RawData {
        let zone = TimeZone.current
        let clock = ContinuousClock(), began = clock.now
        var months: [ClosedRange<Int>] = []
        var lo = days.lowerBound
        while lo <= days.upperBound {
            let hi = min(lo + 30, days.upperBound)
            months.append(lo...hi)
            lo = hi + 1
        }
        var r = RawData(firstDay: firstDay, days: count)
        r.dailySteps = [Double?](repeating: nil, count: count)
        try await withThrowingTaskGroup(of: RawData.self) { group in
            var next = 0, done = 0
            while next < min(Self.parallelMonths, months.count) {
                let m = months[next]
                next += 1
                group.addTask { try await self.month(m, firstDay: firstDay, count: count, zone: zone) }
            }
            while let part = try await group.next() {
                r.append(part)
                done += 1
                progress?(Double(done) / Double(months.count))
                if next < months.count {
                    let m = months[next]
                    next += 1
                    group.addTask { try await self.month(m, firstDay: firstDay, count: count, zone: zone) }
                }
            }
        }
        r.sleep.sort { $0.start < $1.start }
        r.heartRate.sort { $0.time < $1.time }
        r.hrv.sort { $0.start < $1.start }
        let single: [WritableKeyPath<RawData, [RawData.Value]>] = [\.respiratory, \.spo2, \.wristTemperature, \.restingHeartRate, \.vo2Max, \.bodyMass]
        for keyPath in single {
            r[keyPath: keyPath].sort { $0.time < $1.time }
        }
        r.intradaySteps.sort { $0.start < $1.start }
        // A workout that crosses a month boundary comes back twice.
        var seen = Set<String>()
        r.workouts = r.workouts.sorted { $0.start < $1.start }.filter { seen.insert("\($0.start)-\($0.end)-\($0.activity)").inserted }
        let seconds = (clock.now - began).components.seconds
        // How much there was says something about the person: private in the system log (shown while debugging).
        log.notice("read \(days.count) days in \(seconds) s: \(r.heartRate.count, privacy: .private) heart rate, \(r.hrv.count, privacy: .private) HRV, \(r.workouts.count, privacy: .private) workouts")
        // Any app the person allows can write to Health: what cannot be a measurement stops here.
        return r.sanitized()
    }

    /// One month of every stream, as a part of a history of `count` days.
    private func month(_ days: ClosedRange<Int>, firstDay: Int, count: Int, zone: TimeZone) async throws -> RawData {
        let clock = ContinuousClock(), began = clock.now
        let start = LocalTime.date(firstDay + days.lowerBound * 86_400, in: zone)
        let end = LocalTime.date(firstDay + (days.upperBound + 1) * 86_400, in: zone)
        var r = RawData(firstDay: firstDay, days: count)
        r.dailySteps = [Double?](repeating: nil, count: count)
        let strict = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        func local(_ d: Date) -> Int { LocalTime.seconds(d, in: zone) }

        // The two slow streams run side by side with the rest.
        async let heartRate = heartRates(predicate: strict, zone: zone)
        async let hrv = hrvWindows(predicate: strict, zone: zone)

        // Sleep stages, every source: the engine picks one source per night.
        let sleep = try await HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: strict)],
            sortDescriptors: []).result(for: store)
        for s in sleep {
            guard let stage = Self.stage(s.value) else { continue }
            r.sleep.append(.init(start: local(s.startDate), end: local(s.endDate), stage: stage, source: Self.sourceID(s)))
        }

        let bpm = HKUnit.count().unitDivided(by: .minute())
        r.restingHeartRate = try await values(.restingHeartRate, unit: bpm, predicate: strict, zone: zone)
        r.respiratory = try await values(.respiratoryRate, unit: bpm, predicate: strict, zone: zone)
        r.spo2 = try await values(.oxygenSaturation, unit: .percent(), predicate: strict, zone: zone)
        r.wristTemperature = try await values(.appleSleepingWristTemperature, unit: .degreeCelsius(), predicate: strict, zone: zone)
        r.vo2Max = try await values(.vo2Max, unit: HKUnit(from: "ml/kg*min"), predicate: strict, zone: zone)
        r.bodyMass = try await values(.bodyMass, unit: .gramUnit(with: .kilo), predicate: strict, zone: zone)

        // Steps per calendar day, merged across sources by Health.
        let daily = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
        let collection = try await daily.result(for: store)
        var perDay: [(Int, Double?)] = []
        collection.enumerateStatistics(from: start, to: end) { stats, _ in
            perDay.append((LocalTime.day(stats.startDate, firstDay: firstDay, in: zone), stats.sumQuantity()?.doubleValue(for: .count())))
        }
        for (d, value) in perDay where d >= 0 && d < r.dailySteps.count {
            r.dailySteps[d] = value
        }

        // Steps through the day from the watch only (the phone counts the same steps again).
        let steps = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.stepCount), predicate: strict)],
            sortDescriptors: []).result(for: store)
        for s in steps where (s.sourceRevision.productType ?? "").hasPrefix("Watch") {
            r.intradaySteps.append(.init(start: local(s.startDate), end: local(s.endDate), value: s.quantity.doubleValue(for: .count())))
        }

        // Workouts overlapping the range, whole. A workout with no duration is dropped (the probe found one).
        let overlap = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let workouts = try await HKSampleQueryDescriptor(
            predicates: [.workout(overlap)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]).result(for: store)
        for w in workouts where w.duration > 0 {
            let stats = w.statistics(for: HKQuantityType(.heartRate))
            r.workouts.append(.init(activity: Self.activity(w.workoutActivityType), start: local(w.startDate), end: local(w.endDate),
                                    minutes: w.duration / 60,
                                    hrAvg: stats?.averageQuantity()?.doubleValue(for: bpm),
                                    hrMax: stats?.maximumQuantity()?.doubleValue(for: bpm),
                                    zones: nil))
        }

        r.heartRate = try await heartRate
        r.hrv = try await hrv
        let took = clock.now - began
        let seconds = Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18
        log.notice("days \(days.lowerBound)-\(days.upperBound): \(r.heartRate.count, privacy: .private) heart rate, \(r.hrv.count, privacy: .private) HRV in \(seconds, format: .fixed(precision: 1)) s")
        return r
    }

    // MARK: heart rate, point by point

    /// The heart rate between two moments of the engine's clock: one workout's, for its page.
    func heartRate(from: Int, to: Int) async throws -> [RawData.HeartRate] {
        let zone = TimeZone.current
        let predicate = HKQuery.predicateForSamples(withStart: LocalTime.date(from, in: zone), end: LocalTime.date(to, in: zone), options: [])
        return try await heartRates(predicate: predicate, zone: zone)
    }

    /// Every heart-rate value in the range (5 seconds apart inside workouts). Only the samples Health marked as
    /// taken while still carry a motion flag (1), found with a second, small query; the rest get 0. Asking the
    /// series query for each value's sample instead is what made the first version slow.
    func heartRates(predicate: NSPredicate, zone: TimeZone) async throws -> [RawData.HeartRate] {
        let stillPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            predicate,
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyHeartRateMotionContext, operatorType: .equalTo,
                                        value: NSNumber(value: HKHeartRateMotionContext.sedentary.rawValue))
        ])
        let still = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: stillPredicate)],
            sortDescriptors: []).result(for: store)
        let stillStarts = Set(still.map(\.startDate.timeIntervalSinceReferenceDate))
        let unit = HKUnit.count().unitDivided(by: .minute())
        let box = Collector<RawData.HeartRate>()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let query = HKQuantitySeriesSampleQuery(quantityType: HKQuantityType(.heartRate), predicate: predicate) {
                _, quantity, interval, _, done, error in
                if let error {
                    box.finish { continuation.resume(throwing: error) }
                    return
                }
                if let quantity, let interval {
                    let motion = stillStarts.contains(interval.start.timeIntervalSinceReferenceDate) ? 1 : 0
                    box.append(.init(time: LocalTime.seconds(interval.start, in: zone), bpm: quantity.doubleValue(for: unit), motion: motion))
                }
                if done { box.finish { continuation.resume() } }
            }
            store.execute(query)
        }
        return box.items
    }

    // MARK: HRV: Apple's SDNN window with RMSSD from its beat series

    func hrvWindows(predicate: NSPredicate, zone: TimeZone) async throws -> [RawData.HRVWindow] {
        let sdnn = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRateVariabilitySDNN), predicate: predicate)],
            sortDescriptors: []).result(for: store)
        let series = try await HKSampleQueryDescriptor(
            predicates: [.sample(type: HKSeriesType.heartbeat(), predicate: predicate)],
            sortDescriptors: []).result(for: store)
        var byStart: [Int: [HKHeartbeatSeriesSample]] = [:]
        for case let s as HKHeartbeatSeriesSample in series {
            byStart[Int(s.startDate.timeIntervalSince1970), default: []].append(s)
        }
        // Each window with the beat series recorded with it (same start and end within 2 seconds), if any.
        let windows: [(HKQuantitySample, HKHeartbeatSeriesSample?)] = sdnn.map { v in
            let key = Int(v.startDate.timeIntervalSince1970)
            var match: HKHeartbeatSeriesSample?
            for k in (key - 2)...(key + 2) {
                for s in byStart[k] ?? [] where abs(s.endDate.timeIntervalSince(v.endDate)) < 2 {
                    match = s
                }
            }
            return (v, match)
        }
        // The beat series, a few queries at a time.
        var beats = [[BeatSeries.Beat]](repeating: [], count: windows.count)
        try await withThrowingTaskGroup(of: (Int, [BeatSeries.Beat]).self) { group in
            var next = 0
            func nextWithSeries() -> Int? {
                while next < windows.count {
                    defer { next += 1 }
                    if windows[next].1 != nil { return next }
                }
                return nil
            }
            for _ in 0..<Self.parallelBeatSeries {
                guard let i = nextWithSeries(), let s = windows[i].1 else { break }
                group.addTask { (i, try await self.beats(s)) }
            }
            while let (i, b) = try await group.next() {
                beats[i] = b
                if let j = nextWithSeries(), let s = windows[j].1 {
                    group.addTask { (j, try await self.beats(s)) }
                }
            }
        }
        return windows.indices.map { i in
            let v = windows[i].0
            return BeatSeries.window(start: LocalTime.seconds(v.startDate, in: zone), end: LocalTime.seconds(v.endDate, in: zone),
                                     sdnn: v.quantity.doubleValue(for: .secondUnit(with: .milli)), beats: beats[i])
        }
    }

    func beats(_ series: HKHeartbeatSeriesSample) async throws -> [BeatSeries.Beat] {
        let box = Collector<BeatSeries.Beat>()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let query = HKHeartbeatSeriesQuery(heartbeatSeries: series) { _, time, gap, done, error in
                if let error {
                    box.finish { continuation.resume(throwing: error) }
                    return
                }
                box.append(BeatSeries.Beat(time: time, precededByGap: gap))
                if done { box.finish { continuation.resume() } }
            }
            store.execute(query)
        }
        return box.items
    }

    // MARK: single values

    func values(_ id: HKQuantityTypeIdentifier, unit: HKUnit, predicate: NSPredicate, zone: TimeZone) async throws -> [RawData.Value] {
        let samples = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id), predicate: predicate)],
            sortDescriptors: []).result(for: store)
        return samples.map { RawData.Value(time: LocalTime.seconds($0.startDate, in: zone), value: $0.quantity.doubleValue(for: unit)) }
    }

    // MARK: mapping

    static func stage(_ value: Int) -> RawData.Stage? {
        switch HKCategoryValueSleepAnalysis(rawValue: value) {
        case .inBed: return .inBed
        case .awake: return .awake
        case .asleepCore: return .core
        case .asleepDeep: return .deep
        case .asleepREM: return .rem
        case .asleepUnspecified: return .unspecified
        default: return nil
        }
    }

    /// A stable number for a source (FNV-1a of its bundle identifier): two sources writing the same night stay apart.
    static func sourceID(_ s: HKSample) -> Int {
        var h: UInt32 = 2_166_136_261
        for b in s.sourceRevision.source.bundleIdentifier.utf8 {
            h = (h ^ UInt32(b)) &* 16_777_619
        }
        return Int(h & 0x7FFF_FFFF)
    }

    /// The names Health's export uses, which the engine knows (strength minutes come from the first two).
    static func activity(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .traditionalStrengthTraining: return "TraditionalStrengthTraining"
        case .functionalStrengthTraining: return "FunctionalStrengthTraining"
        case .running: return "Running"
        case .walking: return "Walking"
        case .cycling: return "Cycling"
        case .hiking: return "Hiking"
        case .swimming: return "Swimming"
        case .highIntensityIntervalTraining: return "HighIntensityIntervalTraining"
        case .coreTraining: return "CoreTraining"
        case .crossTraining: return "CrossTraining"
        case .elliptical: return "Elliptical"
        case .rowing: return "Rowing"
        case .stairClimbing: return "StairClimbing"
        case .yoga: return "Yoga"
        case .basketball: return "Basketball"
        case .soccer: return "Soccer"
        case .tennis: return "Tennis"
        default: return "Other"
        }
    }
}

/// Collects what a callback query hands over, from HealthKit's queue, and resumes its continuation once.
final class Collector<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [T] = []
    private var finished = false

    func append(_ item: T) {
        lock.lock(); defer { lock.unlock() }
        if !finished { list.append(item) }
    }

    func finish(_ resume: () -> Void) {
        lock.lock()
        let first = !finished
        finished = true
        lock.unlock()
        if first { resume() }
    }

    var items: [T] {
        lock.lock(); defer { lock.unlock() }
        return list
    }
}

extension RawData {
    /// Adds the streams of `part`, a piece of the same history read on its own.
    mutating func append(_ part: RawData) {
        sleep += part.sleep
        heartRate += part.heartRate
        hrv += part.hrv
        respiratory += part.respiratory
        spo2 += part.spo2
        wristTemperature += part.wristTemperature
        restingHeartRate += part.restingHeartRate
        vo2Max += part.vo2Max
        bodyMass += part.bodyMass
        intradaySteps += part.intradaySteps
        workouts += part.workouts
        for (d, value) in part.dailySteps.enumerated() where value != nil && d < dailySteps.count {
            dailySteps[d] = value
        }
    }
}
