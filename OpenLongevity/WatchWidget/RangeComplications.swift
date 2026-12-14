import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// The new look on the watch face and in the Smart Stack: the last nights on the band, each measure as a place on
/// its own line, and Body Age. Like the phone's lock screen, they show the glance the phone sent: places and
/// words, no measurements.

struct HorizonComplication: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.watch.horizon", provider: GlanceProvider()) { entry in
            HorizonComplicationView(entry: entry)
        }
        .configurationDisplayName(tr ? "Ufuk" : "Horizon")
        .description(tr ? "Son gecelerin, alışılmış aralığının bandında." : "Your last nights on the band of your usual range.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

private func measureComplication(_ kind: Trail.Measure.Kind, id: String) -> some WidgetConfiguration {
    let lang = widgetLanguage(nil), name = Trail.name(kind, lang)
    // A String, not a literal in the call: as a literal it is a localization key to WidgetKit, and one with a value
    // written into it stops the extension as it starts (see the phone's measureWidget).
    let about: String = lang == .tr ? "\(name): dün gece alışılmış aralığının neresindeydi."
                                    : "\(name): where last night sat against your usual range."
    return StaticConfiguration(kind: id, provider: GlanceProvider()) { entry in
        MeasureComplicationView(entry: entry, kind: kind)
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
}

struct HRVComplication: Widget {
    var body: some WidgetConfiguration { measureComplication(.hrv, id: "OpenLongevity.watch.hrv") }
}

struct SleepHRComplication: Widget {
    var body: some WidgetConfiguration { measureComplication(.sleepHR, id: "OpenLongevity.watch.sleepHR") }
}

struct RespirationComplication: Widget {
    var body: some WidgetConfiguration { measureComplication(.resp, id: "OpenLongevity.watch.resp") }
}

struct WristTempComplication: Widget {
    var body: some WidgetConfiguration { measureComplication(.wtemp, id: "OpenLongevity.watch.wtemp") }
}

struct BodyAgeComplication: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.watch.bodyAge", provider: GlanceProvider()) { entry in
            BodyAgeComplicationView(entry: entry)
        }
        .configurationDisplayName("Body Age")
        .description(tr ? "Body Age’in ve aralığı." : "Your Body Age and its range.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct HorizonComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var headline: String { g?.headline(lang) ?? (lang == .tr ? "iPhone’u aç" : "Open on iPhone") }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder var content: some View {
        if family == .accessoryInline {
            Text(headline).privacySensitive()
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(headline).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                HorizonGlance(trail: g?.trail ?? []).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .privacySensitive()
        }
    }
}

struct MeasureComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry
    let kind: Trail.Measure.Kind

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var mark: Glance.Mark? { g?.mark(kind) }
    var name: String { Trail.name(kind, lang) }
    var word: String { g == nil ? (lang == .tr ? "iPhone’u aç" : "Open on iPhone") : Trail.word(kind, side: mark?.side, lang) }

    var icon: String {
        switch kind {
        case .hrv: return "waveform.path.ecg"
        case .sleepHR: return "heart.fill"
        case .resp: return "wind"
        case .wtemp: return "thermometer.medium"
        case .sleep: return "bed.double.fill"
        case .load: return "flame.fill"
        }
    }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: icon)) \(mark?.number.map { $0 + " · " } ?? "")\(word)").privacySensitive()
        case .accessoryCorner:
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .widgetAccentable()
                .widgetLabel { Text(mark?.number ?? word).privacySensitive() }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                // With numbers on (the person's choice on the phone) the name's line carries the number.
                Text(mark?.number.map { "\(name) · \($0)" } ?? name)
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(word).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, weight: 4).frame(height: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        default:
            ZStack {
                AccessoryWidgetBackground()
                RangeRing(from: mark?.from, to: mark?.to, dot: mark?.dot).padding(4)
                if let value = mark?.value {
                    Text(value).font(.system(size: 13, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 10)
                } else {
                    Image(systemName: icon).font(.system(size: 13, weight: .bold))
                }
            }
            .privacySensitive()
        }
    }
}

struct BodyAgeComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var text: (value: String, label: String, range: String?)? { g?.healthAgeText(lang) }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder var content: some View {
        let value = text?.value ?? "–"
        switch family {
        case .accessoryInline:
            Text("\(HealthspanPage.bodyAge) \(value)").privacySensitive()
        case .accessoryCorner:
            Image(systemName: "hourglass")
                .font(.system(size: 18, weight: .semibold))
                .widgetAccentable()
                .widgetLabel { Text(value).monospacedDigit().privacySensitive() }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(HealthspanPage.bodyAge).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Text(value).font(.system(size: 24, weight: .heavy)).monospacedDigit().widgetAccentable()
                if let range = text?.range {
                    Text(range).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "hourglass").font(.system(size: 11, weight: .bold)).widgetAccentable()
                    Text(value).font(.system(size: 15, weight: .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(4)
            }
            .privacySensitive()
        }
    }
}
