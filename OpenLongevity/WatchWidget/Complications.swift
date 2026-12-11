import Presentation
import SwiftUI
import Sync
import WidgetKit

/// Watch face complications and the Smart Stack: the same glance as the phone's lock screen.
@main
struct OpenLongevityComplications: WidgetBundle {
    var body: some Widget {
        RecoveryComplication()
        SleepComplication()
        LoadComplication()
        HorizonComplication()
        BodyAgeComplication()
        HRVComplication()
        SleepHRComplication()
        RespirationComplication()
        WristTempComplication()
    }
}

struct RecoveryComplication: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.watch.recovery", provider: GlanceProvider()) { entry in
            RecoveryComplicationView(entry: entry)
        }
        .configurationDisplayName(tr ? "Toparlanma" : "Recovery")
        .description(tr ? "Bu sabahın kelimesi ve şeritteki yeri." : "This morning's word and its place on the scale.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct SleepComplication: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.watch.sleep", provider: GlanceProvider()) { entry in
            MetricComplicationView(entry: entry, metric: .sleep)
        }
        .configurationDisplayName(tr ? "Uyku" : "Sleep")
        .description(tr ? "Dün gecenin uyku süresi." : "Last night's sleep.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct LoadComplication: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.watch.load", provider: GlanceProvider()) { entry in
            MetricComplicationView(entry: entry, metric: .load)
        }
        .configurationDisplayName(tr ? "Yük" : "Load")
        .description(tr ? "Son 7 günün nabız yükü." : "The last 7 days' heart-rate load.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct RecoveryComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }
    var word: String { g?.word(lang) ?? (tr ? "iPhone’u aç" : "Open on iPhone") }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "circle.lefthalf.filled")) \(word)").privacySensitive()
        case .accessoryCorner:
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 20, weight: .semibold))
                .widgetAccentable()
                .widgetLabel { Text(word).privacySensitive() }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(tr ? "Toparlanma" : "Recovery").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Text(word).font(.system(size: 20, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7).widgetAccentable()
                if let line = g?.scoresLine(lang) {
                    Text(line).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        default:
            ZStack {
                AccessoryWidgetBackground()
                GaugeRing(position: g?.recoveryPosition).padding(5)
                Image(systemName: "waveform.path.ecg").font(.system(size: 13, weight: .bold)).widgetAccentable()
            }
            .privacySensitive()
        }
    }
}

struct MetricComplicationView: View {
    enum Metric { case sleep, load }

    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry
    let metric: Metric

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var value: String {
        switch metric {
        case .sleep: return g?.sleepText ?? "–"
        case .load: return g?.loadText(lang) ?? "–"
        }
    }
    var icon: String { metric == .sleep ? "bed.double.fill" : "flame.fill" }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryCorner:
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .widgetAccentable()
                .widgetLabel { Text(value).monospacedDigit().privacySensitive() }
        case .accessoryInline:
            Text("\(Image(systemName: icon)) \(value)").privacySensitive()
        case .accessoryRectangular:
            // The Smart Stack: the value, and where it sits against the typical night or the usual week.
            let mark = g?.mark(metric == .sleep ? .sleep : .load)
            VStack(alignment: .leading, spacing: 1) {
                Text(Trail.word(metric == .sleep ? .sleep : .load, side: mark?.side, lang))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                Text(value).font(.system(size: 22, weight: .heavy)).monospacedDigit().widgetAccentable()
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, weight: 4).frame(height: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: icon).font(.system(size: 11, weight: .bold)).widgetAccentable()
                    Text(value)
                        .font(.system(size: 15, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(4)
            }
            .privacySensitive()
        }
    }
}
