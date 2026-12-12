import Foundation
import HealthKit
import WidgetKit

/// Health wakes the app when new samples arrive, but only while the phone is unlocked (the probe of
/// 10 December 2026: 117 wakes in 13 hours, none while locked). Observer queries must be registered on
/// every launch, background launches included.
final class BackgroundUpdates: @unchecked Sendable {
    static let shared = BackgroundUpdates()
    private let store = HKHealthStore()
    private var started = false

    /// Heart rate arrives every few minutes: hourly is enough. The rest as it comes (sleep first thing
    /// in the morning).
    static let watched: [(HKSampleType, HKUpdateFrequency)] = [
        (HKCategoryType(.sleepAnalysis), .immediate),
        (HKQuantityType(.heartRateVariabilitySDNN), .immediate),
        (HKQuantityType(.restingHeartRate), .immediate),
        (HKObjectType.workoutType(), .immediate),
        (HKQuantityType(.heartRate), .hourly)
    ]

    func start(onWake: @escaping @Sendable () async -> Void) {
        guard !started, HKHealthStore.isHealthDataAvailable() else { return }
        started = true
        // New steps only refresh the widgets that show steps (they read Health themselves); no update of the app's numbers.
        let steps = HKQuantityType(.stepCount)
        store.enableBackgroundDelivery(for: steps, frequency: .hourly) { _, _ in }
        store.execute(HKObserverQuery(sampleType: steps, predicate: nil) { _, done, error in
            if error == nil {
                WidgetCenter.shared.reloadTimelines(ofKind: "OpenLongevity.steps")
                WidgetCenter.shared.reloadTimelines(ofKind: "OpenLongevity.stepsSleep")
            }
            done()
        })
        for (type, frequency) in Self.watched {
            store.enableBackgroundDelivery(for: type, frequency: frequency) { _, _ in }
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, done, error in
                Task {
                    if error == nil { await onWake() }
                    done()
                }
            }
            store.execute(query)
        }
    }
}
