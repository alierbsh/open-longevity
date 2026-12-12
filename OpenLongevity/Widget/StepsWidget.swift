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
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: StepsEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var lang: Language { entry.lang }
    var tr: Bool { lang == .tr }
    var now: Int { LocalTime.seconds(entry.date) }
    /// Only today's reading counts; an earlier one waits for the phone to be unlocked.
    var steps: StepsGlance? { entry.steps.flatMap { $0.isToday(now: now) ? $0 : nil } }
    var count: String { steps?.countText(lang) ?? "–" }
    var waiting: String { tr ? "kilit açılınca güncellenir" : "updates when unlocked" }

    var body: some View {
        content.faceBackground {
            switch family {
            case .systemSmall, .systemMedium: NightBackground()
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
            HStack(alignment: .top, spacing: 16) {
                summary
                VStack(spacing: 0) {
                    DayBars(days: steps?.week ?? []).privacySensitive()
                    dayLabels.padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)
        default:
            VStack(alignment: .leading, spacing: 0) {
                summary
                Spacer(minLength: 6)
                DayBars(days: steps?.week ?? []).frame(height: 28).privacySensitive()
                dayLabels.padding(.top, 4)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                WidgetCaption(text: tr ? "Adım" : "Steps")
                Spacer(minLength: 4)
                if let s = steps {
                    Text(s.readText(now: now, lang)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            WidgetNumber(text: count, size: 40).padding(.top, 4).privacySensitive()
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

// MARK: - Steps and sleep

/// Steps and sleep in one widget: today's count as the Steps widget reads it from Health, and last night's sleep
/// from the glance the app wrote.
struct StepsSleepWidget: Widget {
    static let kind = "OpenLongevity.stepsSleep"

    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: Self.kind, provider: StepsSleepProvider()) { entry in
            StepsSleepWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Adım ve uyku" : "Steps and sleep")
        .description(tr ? "Bugünkü adımların ve dün geceki uykun, tek widget’ta." : "Today's steps and last night's sleep in one widget.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct StepsSleepEntry: TimelineEntry {
    let date: Date
    let steps: StepsGlance?
    let glance: Glance?
    let lang: Language
}

struct StepsSleepProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsSleepEntry {
        StepsSleepEntry(date: Date(), steps: nil, glance: nil, lang: widgetLanguage(nil))
    }

    func getSnapshot(in context: Context, completion: @escaping (StepsSleepEntry) -> Void) {
        Task { completion(await Self.entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsSleepEntry>) -> Void) {
        Task {
            let entry = await Self.entry()
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
        }
    }

    /// The steps as the Steps widget reads them, and the glance the app wrote last.
    static func entry() async -> StepsSleepEntry {
        let steps = await StepsProvider.entry()
        return StepsSleepEntry(date: steps.date, steps: steps.steps, glance: AppGroup.glanceURL.flatMap { GlanceFile.read(from: $0) },
                               lang: steps.lang)
    }
}

struct StepsSleepWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: StepsSleepEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var lang: Language { entry.lang }
    var tr: Bool { lang == .tr }
    var now: Int { LocalTime.seconds(entry.date) }
    /// Only today's reading counts, as in the Steps widget.
    var steps: StepsGlance? { entry.steps.flatMap { $0.isToday(now: now) ? $0 : nil } }
    var count: String { steps?.countText(lang) ?? "–" }
    var waiting: String { tr ? "kilit açılınca güncellenir" : "updates when unlocked" }
    var g: Glance? { entry.glance }
    var sleep: String { g?.sleepText ?? "–" }
    var stepsName: String { tr ? "Adım" : "Steps" }
    var sleepName: String { tr ? "Uyku" : "Sleep" }

    var body: some View {
        content.faceBackground {
            switch family {
            case .systemSmall, .systemMedium: NightBackground()
            default: Color.clear
            }
        }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "figure.walk")) \(count) · \(Image(systemName: "moon.fill")) \(sleep)").privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                lockLine("figure.walk", count, stepsName)
                lockLine("moon.fill", sleep, sleepName)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        case .systemMedium:
            HStack(alignment: .top, spacing: 14) {
                half(stepsName, steps?.readText(now: now, lang), count, steps.map { $0.detail(lang) } ?? waiting) {
                    DayBars(days: steps?.week ?? []).frame(height: 26)
                }
                Rectangle().fill(Theme.hair).frame(width: 1)
                half(sleepName, nil, sleep, g?.sleepDetail(lang) ?? " ") {
                    SleepSpan(onset: g?.sleepOnset, wake: g?.sleepWake, color: Theme.state(g?.mark(.sleep)?.side ?? 0))
                }
            }
            .padding(16)
        default:
            VStack(alignment: .leading, spacing: 0) {
                row(stepsName, steps == nil ? waiting : (steps?.shortDetail(lang) ?? ""), count)
                Rectangle().fill(Theme.hair).frame(height: 1).padding(.vertical, 9)
                row(sleepName, g?.sleepDetail(lang) ?? "", sleep)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The small widget's half: the name with its note beside it, the number under them.
    func row(_ name: String, _ note: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                WidgetCaption(text: name)
                Spacer(minLength: 2)
                Text(note).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7).privacySensitive()
            }
            WidgetNumber(text: value, size: 34).privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The medium widget's half: the name (and when it was read), the number, a line about it, a small picture.
    func half<Foot: View>(_ name: String, _ read: String?, _ value: String, _ detail: String,
                          @ViewBuilder foot: () -> Foot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                WidgetCaption(text: name)
                Spacer(minLength: 4)
                if let read {
                    Text(read).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            WidgetNumber(text: value, size: 36).padding(.top, 2).privacySensitive()
            Text(detail).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.7).privacySensitive()
            Spacer(minLength: 6)
            foot().privacySensitive()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// A line of the lock-screen widget: "8432 Steps".
    func lockLine(_ icon: String, _ value: String, _ name: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).frame(width: 16)
            Text(value).font(.system(size: 19, weight: .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}
