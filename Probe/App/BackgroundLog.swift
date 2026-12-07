import Foundation
import HealthKit
import UIKit

struct WakeEvent: Codable, Identifiable {
    var id: String { type + "\(time.timeIntervalSince1970)" }
    let type: String
    let time: Date
    let locked: Bool
    let newestEnd: Date?
    let errorCode: Int?
}

/// Registers observer queries with background delivery and logs every wake-up.
/// Each log line keeps only times and error codes, never health values.
final class BackgroundLog {
    static let shared = BackgroundLog()
    let store = HKHealthStore()
    private let queue = DispatchQueue(label: "probe.bglog")
    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("wakes.json")
    }

    static let watched: [(String, HKSampleType)] = [
        ("sleep", HKCategoryType(.sleepAnalysis)),
        ("hrv", HKQuantityType(.heartRateVariabilitySDNN)),
        ("heartRate", HKQuantityType(.heartRate)),
        ("restingHR", HKQuantityType(.restingHeartRate)),
        ("workout", HKObjectType.workoutType())
    ]

    func start() {
        for (name, type) in Self.watched {
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, done, error in
                guard let self else { done(); return }
                Task {
                    await self.record(name: name, type: type, error: error)
                    done()
                }
            }
            store.execute(query)
        }
    }

    func record(name: String, type: HKSampleType, error: Error?) async {
        let locked = await MainActor.run { !UIApplication.shared.isProtectedDataAvailable }
        var newest: Date?
        var code = (error as NSError?)?.code
        if error == nil {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.sample(type: type)],
                sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
                limit: 1)
            do {
                newest = try await descriptor.result(for: store).first?.endDate
            } catch {
                code = (error as NSError).code
            }
        }
        append(WakeEvent(type: name, time: Date(), locked: locked, newestEnd: newest, errorCode: code))
    }

    func load() -> [WakeEvent] {
        queue.sync { readAll() }
    }

    func clear() {
        queue.sync { try? FileManager.default.removeItem(at: url) }
    }

    private func readAll() -> [WakeEvent] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([WakeEvent].self, from: data)) ?? []
    }

    private func append(_ event: WakeEvent) {
        queue.sync {
            var list = readAll()
            list.append(event)
            if list.count > 3000 { list.removeFirst(list.count - 3000) }
            if let data = try? JSONEncoder().encode(list) {
                try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }
}
