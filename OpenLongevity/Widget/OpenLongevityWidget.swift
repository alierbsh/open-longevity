import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// The widget never reads Health (it cannot while the phone is locked); it shows the glance the app wrote
/// last: words and positions only, no measured values.
struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance?
}

struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: Date(), glance: nil) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        // The app reloads the timeline after each update; this only keeps an idle widget fresh.
        completion(Timeline(entries: [current()], policy: .after(Date().addingTimeInterval(60 * 60))))
    }

    func current() -> GlanceEntry {
        GlanceEntry(date: Date(), glance: AppGroup.glanceURL.flatMap { GlanceFile.read(from: $0) })
    }
}

struct GlanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var lang: Language { Locale.current.language.languageCode?.identifier == "tr" ? .tr : .en }
    var tr: Bool { lang == .tr }

    var word: String {
        guard let g = entry.glance else { return tr ? "Uygulamayı aç" : "Open the app" }
        switch g.recovery {
        case .noData: return Words.noData(lang)
        case .calibrating: return Words.calibrating(lang)
        case .partial, .full: return Words.level(g.recoveryLevel, lang)
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(entry.glance?.line(lang) ?? word).privacySensitive()
        case .accessoryCircular:
            Gauge(value: (entry.glance?.recoveryPosition ?? 0) + 3, in: 0...6) {
                Image(systemName: "heart")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(tr ? "Toparlanma" : "Recovery").font(.caption2).foregroundStyle(.secondary)
                Text(word).font(.headline).privacySensitive()
                if let line = entry.glance?.line(lang) {
                    Text(line).font(.caption2).lineLimit(1).privacySensitive()
                }
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text((tr ? "Toparlanma" : "Recovery").uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.secondary)
                Text(word)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Theme.label)
                    .minimumScaleFactor(0.7)
                    .privacySensitive()
                Spacer(minLength: 0)
                if let line = entry.glance?.line(lang) {
                    Text(line).font(.caption2).foregroundStyle(Theme.secondary).lineLimit(2).privacySensitive()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

@main
struct OpenLongevityWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OpenLongevity", provider: GlanceProvider()) { entry in
            GlanceView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Open Longevity")
        .description(Locale.current.language.languageCode?.identifier == "tr" ? "Toparlanma ve uyku, tek bakışta." : "Recovery and sleep at a glance.")
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}
