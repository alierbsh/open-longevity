import Engine
import Foundation
import HealthKit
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
            age = now.timeIntervalSince(birth) / (365.2425 * 86_400)
        }
        var female: Bool?
        if let sex = try? store.biologicalSex().biologicalSex, sex != .notSet {
            female = sex == .female
        }
        return (age, female)
    }

    /// Calendar days `days` of a history whose day 0 starts at `firstDay`, numbered for a ledger of `count` days.
    /// Read a month at a time: a year of workout heart rate is about a million points.
    func raw(_ days: ClosedRange<Int>, firstDay: Int, count: Int) async throws -> RawData {
        let zone = TimeZone.current
        var r = RawData(firstDay: firstDay, days: count)
        r.dailySteps = [Double?](repeating: nil, count: count)
        var lo = days.lowerBound
        while lo <= days.upperBound {
            let hi = min(lo + 30, days.upperBound)
            let start = LocalTime.date(firstDay + lo * 86_400, in: zone)
            let end = LocalTime.date(firstDay + (hi + 1) * 86_400, in: zone)
            try await read(into: &r, start: start, end: end, firstDay: firstDay, zone: zone)
            lo = hi + 1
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
        return r
    }

    private func read(into r: inout RawData, start: Date, end: Date, firstDay: Int, zone: TimeZone) async throws {
        let strict = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        func local(_ d: Date) -> Int { LocalTime.seconds(d, in: zone) }

        // Sleep stages, every source: the engine picks one source per night.
        let sleep = try await HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: strict)],
            sortDescriptors: []).result(for: store)
        for s in sleep {
            guard let stage = Self.stage(s.value) else { continue }
            r.sleep.append(.init(start: local(s.startDate), end: local(s.endDate), stage: stage, source: Self.sourceID(s)))
        }

        r.heartRate += try await heartRates(start: start, end: end, zone: zone)
        r.hrv += try await hrvWindows(predicate: strict, zone: zone)

        let bpm = HKUnit.count().unitDivided(by: .minute())
        r.restingHeartRate += try await values(.restingHeartRate, unit: bpm, predicate: strict, zone: zone)
        r.respiratory += try await values(.respiratoryRate, unit: bpm, predicate: strict, zone: zone)
        r.spo2 += try await values(.oxygenSaturation, unit: .percent(), predicate: strict, zone: zone)
        r.wristTemperature += try await values(.appleSleepingWristTemperature, unit: .degreeCelsius(), predicate: strict, zone: zone)
        r.vo2Max += try await values(.vo2Max, unit: HKUnit(from: "ml/kg*min"), predicate: strict, zone: zone)
        r.bodyMass += try await values(.bodyMass, unit: .gramUnit(with: .kilo), predicate: strict, zone: zone)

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
    }

    // MARK: heart rate, point by point

    func heartRates(start: Date, end: Date, zone: TimeZone) async throws -> [RawData.HeartRate] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let unit = HKUnit.count().unitDivided(by: .minute())
        let box = Collector<RawData.HeartRate>()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let query = HKQuantitySeriesSampleQuery(quantityType: HKQuantityType(.heartRate), predicate: predicate) {
                _, quantity, interval, sample, done, error in
                if let error {
                    box.finish { continuation.resume(throwing: error) }
                    return
                }
                if let quantity, let interval {
                    // Motion context: 1 still (sedentary), 2 active, 0 not set; -1 when the sample has none.
                    let motion = (sample?.metadata?[HKMetadataKeyHeartRateMotionContext] as? NSNumber)?.intValue ?? -1
                    box.append(.init(time: LocalTime.seconds(interval.start, in: zone), bpm: quantity.doubleValue(for: unit), motion: motion))
                }
                if done { box.finish { continuation.resume() } }
            }
            query.includeSample = true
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
        var out: [RawData.HRVWindow] = []
        for v in sdnn {
            let key = Int(v.startDate.timeIntervalSince1970)
            var match: HKHeartbeatSeriesSample?
            for k in (key - 2)...(key + 2) {
                for s in byStart[k] ?? [] where abs(s.endDate.timeIntervalSince(v.endDate)) < 2 {
                    match = s
                }
            }
            let beats = match == nil ? [] : try await self.beats(match!)
            out.append(BeatSeries.window(start: LocalTime.seconds(v.startDate, in: zone), end: LocalTime.seconds(v.endDate, in: zone),
                                         sdnn: v.quantity.doubleValue(for: .secondUnit(with: .milli)), beats: beats))
        }
        return out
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
