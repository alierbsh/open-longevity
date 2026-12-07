import HealthKit
import SwiftUI
import WidgetKit

struct ProbeEntry: TimelineEntry {
    let date: Date
    let ok: Bool
    let errorCode: Int?
    let ageMinutes: Int?
}

struct ProbeProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProbeEntry {
        ProbeEntry(date: Date(), ok: true, errorCode: nil, ageMinutes: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ProbeEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProbeEntry>) -> Void) {
        Task {
            let entry = await Self.read()
            ProbeShared.appendWidgetRead(.init(time: entry.date, ok: entry.ok, errorCode: entry.errorCode,
                                               newestSampleAgeMinutes: entry.ageMinutes))
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
        }
    }

    // Tries one HealthKit read. While the phone is locked this is expected to fail (error 6).
    static func read() async -> ProbeEntry {
        let store = HKHealthStore()
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        do {
            let result = try await descriptor.result(for: store)
            let age = result.first.map { Int(Date().timeIntervalSince($0.endDate) / 60) }
            return ProbeEntry(date: Date(), ok: true, errorCode: nil, ageMinutes: age)
        } catch {
            return ProbeEntry(date: Date(), ok: false, errorCode: (error as NSError).code, ageMinutes: nil)
        }
    }
}

struct ProbeWidgetView: View {
    let entry: ProbeEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("OL Probe").font(.caption2).foregroundStyle(.secondary)
            Text(entry.ok ? "HealthKit read OK" : "HealthKit error \(entry.errorCode ?? -1)").font(.headline)
            if let age = entry.ageMinutes {
                Text("newest HR \(age) min old").font(.caption)
            }
            Text(entry.date, style: .time).font(.caption2).foregroundStyle(.secondary)
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct ProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OLProbeWidget", provider: ProbeProvider()) { entry in
            ProbeWidgetView(entry: entry)
        }
        .configurationDisplayName("OL Probe")
        .description("Records whether HealthKit can be read each time the widget refreshes.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}
