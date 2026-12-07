import Foundation
import HealthKit

struct WorkoutDensity: Identifiable {
    let id = UUID()
    let ageDays: Int
    let kind: String
    let minutes: Int
    let points: Int
    let medianGap: Double?
}

struct BeatMatch {
    var hrvSamples = 0
    var matched = 0
    var medianBeats = 0
    var withGaps = 0
}

struct DaySteps: Identifiable {
    var id: Date { day }
    let day: Date
    let steps: Double
}

@MainActor
final class Probes: ObservableObject {
    let store = HKHealthStore()
    @Published var authText = "not requested yet"
    @Published var workouts: [WorkoutDensity] = []
    @Published var beats: BeatMatch?
    @Published var steps: [DaySteps] = []
    @Published var wakes: [WakeEvent] = []
    @Published var widgetReads: [ProbeShared.WidgetRead] = []
    @Published var status = ""

    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.heartRate), HKQuantityType(.heartRateVariabilitySDNN), HKSeriesType.heartbeat(),
        HKQuantityType(.restingHeartRate), HKQuantityType(.respiratoryRate), HKQuantityType(.oxygenSaturation),
        HKQuantityType(.appleSleepingWristTemperature), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(),
        HKQuantityType(.stepCount), HKQuantityType(.vo2Max), HKQuantityType(.bodyMass),
        HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)
    ]

    // 1. Permission sheet, then whether the characteristics can be read.
    func requestAccess() async {
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            let birth = (try? store.dateOfBirthComponents()) != nil
            let sex = ((try? store.biologicalSex().biologicalSex) ?? .notSet) != .notSet
            authText = "sheet done · birth date \(birth ? "readable" : "not readable") · sex \(sex ? "readable" : "not readable")"
        } catch {
            authText = "error \((error as NSError).code)"
        }
    }

    // 2. Heart rate density inside the 5 oldest and 5 newest workouts of the last year.
    func runWorkoutDensity() async {
        status = "measuring workouts…"
        do {
            let start = Calendar.current.date(byAdding: .day, value: -365, to: Date())!
            let range = HKQuery.predicateForSamples(withStart: start, end: Date())
            let all = try await HKSampleQueryDescriptor(
                predicates: [.workout(range)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]).result(for: store)
            var picked = Array(all.prefix(5))
            for w in all.suffix(5) where !picked.contains(where: { $0.uuid == w.uuid }) { picked.append(w) }
            var rows: [WorkoutDensity] = []
            for w in picked {
                let times = try await heartRateTimes(from: w.startDate, to: w.endDate)
                rows.append(WorkoutDensity(ageDays: Self.age(w.startDate), kind: Self.kind(w.workoutActivityType),
                                           minutes: Int(w.duration / 60), points: times.count,
                                           medianGap: Self.medianGap(times)))
            }
            workouts = rows
            status = "\(all.count) workouts in the last year"
        } catch {
            status = "workouts error \((error as NSError).code)"
        }
    }

    func heartRateTimes(from start: Date, to end: Date) async throws -> [Date] {
        let range = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKQuantitySeriesSampleQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: range))
        var times: [Date] = []
        for try await result in descriptor.results(for: store) { times.append(result.dateInterval.start) }
        return times.sorted()
    }

    // 3. Does every HRV sample of the last 7 days have a beat-to-beat series with the same window?
    func runBeatMatch() async {
        status = "matching beat series…"
        do {
            let start = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
            let range = HKQuery.predicateForSamples(withStart: start, end: Date())
            let hrv = try await HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(.heartRateVariabilitySDNN), predicate: range)],
                sortDescriptors: []).result(for: store)
            let series = try await HKSampleQueryDescriptor(
                predicates: [.sample(type: HKSeriesType.heartbeat(), predicate: range)],
                sortDescriptors: []).result(for: store)
            var match = BeatMatch()
            match.hrvSamples = hrv.count
            var counts: [Int] = []
            for sample in hrv {
                let hit = series.first {
                    abs($0.startDate.timeIntervalSince(sample.startDate)) < 2 && abs($0.endDate.timeIntervalSince(sample.endDate)) < 2
                }
                guard let beatSeries = hit as? HKHeartbeatSeriesSample else { continue }
                match.matched += 1
                var beats = 0
                var gap = false
                for try await beat in HKHeartbeatSeriesQueryDescriptor(beatSeries).results(for: store) {
                    beats += 1
                    if beat.precededByGap { gap = true }
                }
                counts.append(beats)
                if gap { match.withGaps += 1 }
            }
            counts.sort()
            match.medianBeats = counts.isEmpty ? 0 : counts[counts.count / 2]
            beats = match
            status = "beat series done"
        } catch {
            status = "beat series error \((error as NSError).code)"
        }
    }

    // 6. Daily steps for the chart check.
    func runSteps() async {
        do {
            let calendar = Calendar.current
            let end = calendar.startOfDay(for: Date()).addingTimeInterval(86_400)
            let start = calendar.date(byAdding: .day, value: -7, to: end)!
            let query = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: HKQuantityType(.stepCount),
                                           predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            let collection = try await query.result(for: store)
            var days: [DaySteps] = []
            collection.enumerateStatistics(from: start, to: end) { stats, _ in
                days.append(DaySteps(day: stats.startDate, steps: stats.sumQuantity()?.doubleValue(for: .count()) ?? 0))
            }
            steps = days
        } catch {
            status = "steps error \((error as NSError).code)"
        }
    }

    func refreshLogs() {
        wakes = BackgroundLog.shared.load()
        widgetReads = ProbeShared.loadWidgetReads()
    }

    /// Counts, delays and error codes only. Safe to paste into a chat.
    func summary() -> String {
        var s = "OL Probe summary · \(Date().formatted(date: .abbreviated, time: .shortened))\n"
        s += "permissions: \(authText)\n"
        s += "workouts (age d, kind, min, HR points, median gap s):\n"
        for w in workouts {
            s += "  \(w.ageDays), \(w.kind), \(w.minutes), \(w.points), \(w.medianGap.map { String(format: "%.0f", $0) } ?? "-")\n"
        }
        if let b = beats {
            s += "HRV 7d: \(b.hrvSamples) samples, \(b.matched) with a beat series, median \(b.medianBeats) beats, \(b.withGaps) with gaps\n"
        }
        s += "background wakes: \(wakes.count)\n"
        for (type, list) in Dictionary(grouping: wakes, by: \.type).sorted(by: { $0.key < $1.key }) {
            let locked = list.filter(\.locked).count
            let errors = list.filter { $0.errorCode != nil }.count
            let delays = list.compactMap { e in e.newestEnd.map { e.time.timeIntervalSince($0) / 60 } }.sorted()
            let median = delays.isEmpty ? "-" : String(format: "%.0f", delays[delays.count / 2])
            s += "  \(type): \(list.count) wakes, \(locked) while locked, \(errors) errors, median delay to newest sample \(median) min\n"
        }
        let sleepHours = Dictionary(grouping: wakes.filter { $0.type == "sleep" }) { Calendar.current.component(.hour, from: $0.time) }
        s += "  sleep wakes by hour: " + sleepHours.keys.sorted().map { "\($0)h:\(sleepHours[$0]!.count)" }.joined(separator: " ") + "\n"
        let codes = Set(widgetReads.compactMap(\.errorCode)).sorted()
        s += "widget reads: \(widgetReads.count), ok \(widgetReads.filter(\.ok).count), error codes \(codes)\n"
        return s
    }

    static func age(_ date: Date) -> Int { Int(Date().timeIntervalSince(date) / 86_400) }

    static func medianGap(_ times: [Date]) -> Double? {
        guard times.count > 2 else { return nil }
        let gaps = zip(times.dropFirst(), times).map { $0.timeIntervalSince($1) }.sorted()
        return gaps[gaps.count / 2]
    }

    static func kind(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "run"
        case .walking: return "walk"
        case .cycling: return "cycle"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "strength"
        default: return "other(\(type.rawValue))"
        }
    }
}
