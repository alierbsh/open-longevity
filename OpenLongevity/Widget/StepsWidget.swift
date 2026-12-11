import HealthKit
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// Today's steps, read from Health by the widget itself so the count stays current: whenever the system refreshes
/// it (about every 15 minutes on the home screen) and whenever the app hears of new steps. Health cannot be read
/// while the phone is locked (the probe of 10 December 2026: error 6); the widget then shows its last reading with
/// the time it was taken, and nothing from an earlier day.
struct StepsWidget: Widget {
    static let kind = "OpenLongevity.steps"

    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: Self.kind, provider: StepsProvider()) { entry in
            StepsWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Adım" : "Steps")
        .description(tr ? "Bugünkü adımların, alışılmış günlerine göre; güncel kalır." : "Today's steps against your usual days, kept current.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct StepsEntry: TimelineEntry {
    let date: Date
    let steps: StepsGlance?
    let lang: Language
}

struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: Date(), steps: nil, lang: widgetLanguage(nil)) }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        Task { completion(await Self.entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        Task {
            let entry = await Self.entry()
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
        }
    }

    static func entry() async -> StepsEntry {
        let now = Date()
        let lang = widgetLanguage(AppGroup.glanceURL.flatMap { GlanceFile.read(from: $0) })
        if let fresh = await StepsReader.read(now: now) {
            StepsReader.save(fresh)
            return StepsEntry(date: now, steps: fresh, lang: lang)
        }
        return StepsEntry(date: now, steps: StepsReader.saved(), lang: lang)
    }
}

/// Hourly step sums from Health (merged across sources by Health itself) for the last 28 days and today.
enum StepsReader {
    static let store = HKHealthStore()

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)?.appendingPathComponent("steps.json")
    }

    static func read(now: Date) async -> StepsGlance? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -StepsGlance.usualDays, to: today) else { return nil }
        let samples = HKSamplePredicate.quantitySample(type: HKQuantityType(.stepCount),
                                                       predicate: HKQuery.predicateForSamples(withStart: start, end: now))
        let query = HKStatisticsCollectionQueryDescriptor(predicate: samples, options: .cumulativeSum, anchorDate: today,
                                                          intervalComponents: DateComponents(hour: 1))
        // Locked: Health refuses the read; the last reading stands.
        guard let collection = try? await query.result(for: store) else { return nil }
        var hours: [Double?] = []
        collection.enumerateStatistics(from: start, to: now) { statistics, _ in
            hours.append(statistics.sumQuantity()?.doubleValue(for: .count()))
        }
        guard hours.contains(where: { $0 != nil }) else { return nil }
        return StepsGlance(hours: hours, now: LocalTime.seconds(now))
    }

    static func save(_ s: StepsGlance) {
        guard let url, let data = try? JSONEncoder().encode(s) else { return }
        // Readable after the first unlock since boot, like the glance: the lock screen shows the last reading.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        url.excludeFromBackup()
    }

    static func saved() -> StepsGlance? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(StepsGlance.self, from: data)
    }
}

struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StepsEntry

    var lang: Language { entry.lang }
    var tr: Bool { lang == .tr }
    var now: Int { LocalTime.seconds(entry.date) }
    /// Only today's reading counts; an earlier one waits for the phone to be unlocked.
    var steps: StepsGlance? { entry.steps.flatMap { $0.isToday(now: now) ? $0 : nil } }
    var count: String { steps?.countText(lang) ?? "–" }
    var waiting: String { tr ? "kilit açılınca güncellenir" : "updates when unlocked" }

    var body: some View {
        content.containerBackground(for: .widget) {
            switch family {
            case .systemSmall, .systemMedium: WidgetGlow(color: Theme.healthspan, center: UnitPoint(x: 0.15, y: 0.15), opacity: 0.20)
            default: Color.clear
            }
        }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "figure.walk")) \(count) \(tr ? "adım" : "steps")").privacySensitive()
        case .accessoryCircular:
            Gauge(value: steps?.dayShare ?? 0) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(count).font(.system(size: 14, weight: .heavy)).monospacedDigit().minimumScaleFactor(0.6)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(tr ? "Adım" : "Steps").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(count).font(.system(size: 21, weight: .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .privacySensitive()
                Text(steps == nil ? waiting : (steps?.shortDetail(lang) ?? " "))
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    .privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(alignment: .top, spacing: 14) {
                summary
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    StepBars(week: steps?.week ?? []).frame(height: 70).privacySensitive()
                    dayLabels.padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(14)
        default:
            VStack(alignment: .leading, spacing: 0) {
                summary
                Spacer(minLength: 6)
                StepBars(week: steps?.week ?? []).frame(height: 28).privacySensitive()
                dayLabels.padding(.top, 4)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                WidgetCaption(text: tr ? "Adım" : "Steps", lang: lang)
                Spacer()
                if let s = steps {
                    Text(s.readText(now: now, lang)).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            WidgetNumber(text: count, size: 38).padding(.top, 6).privacySensitive()
            Text(steps.map { $0.detail(lang) } ?? waiting)
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                .lineLimit(2).minimumScaleFactor(0.8)
                .privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder var dayLabels: some View {
        if let s = steps {
            let labels = s.dayLabels(lang)
            HStack {
                Text(labels.first)
                Spacer()
                Text(labels.last)
            }
            .font(.system(size: 10)).foregroundStyle(Theme.secondary)
        }
    }
}

/// The last seven days' steps as bars, today (still going) brighter; on one scale from zero.
struct StepBars: View {
    let week: [Double?]

    var body: some View {
        GeometryReader { g in
            let top = max(week.compactMap { $0 }.max() ?? 1, 1)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(week.indices, id: \.self) { i in
                    UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 1.5, bottomTrailingRadius: 1.5, topTrailingRadius: 3)
                        .fill(i == week.count - 1 ? Theme.healthspan : Theme.healthspan.opacity(0.45))
                        .frame(height: max(g.size.height * (week[i] ?? 0) / top, week[i] == nil ? 0 : 2))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}
