import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// The widgets of the new look: the last nights on the band of the usual range, and each measure as a place on
/// its own line with a word. They show the glance the app wrote. It can be read while the phone is locked, so it
/// carries places and words, and the measurements themselves only when the person turned numbers on in Settings;
/// a row then shows its number too.

struct RangeWidgets: WidgetBundle {
    var body: some Widget {
        HorizonWidget()
        NightRowsWidget()
        SleepLoadRowsWidget()
        HRVWidget()
        SleepHRWidget()
        RespirationWidget()
        WristTempWidget()
    }
}

struct HorizonWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.horizon", provider: GlanceProvider()) { entry in
            HorizonWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Ufuk" : "Horizon")
        .description(tr ? "Son gecelerin, alışılmış aralığının bandında; büyük boyda altı ölçü de var."
                        : "Your last nights on the band of your usual range; the large size adds the six measures.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct NightRowsWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.rows", provider: GlanceProvider()) { entry in
            RowsWidgetView(entry: entry, rest: false)
        }
        .configurationDisplayName(tr ? "Gecenin ölçüleri" : "The night's measures")
        .description(tr ? "HRV, uyku nabzı, solunum ve bilek sıcaklığı, her biri kendi aralığına göre; büyük boyda uyku ve yük de var."
                        : "HRV, sleeping heart rate, breathing and wrist temperature, each against its own range; the large size adds sleep and load.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct SleepLoadRowsWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.rest", provider: GlanceProvider()) { entry in
            RowsWidgetView(entry: entry, rest: true)
        }
        .configurationDisplayName(tr ? "Uyku ve yük" : "Sleep and load")
        .description(tr ? "Uyku tipik gecene, yük alışılmış haftana göre." : "Sleep against your typical night, load against your usual week.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// One measure's widget: its place on its line and its word, at home and on the lock screen.
private func measureWidget(_ kind: Trail.Measure.Kind, id: String) -> some WidgetConfiguration {
    let lang = widgetLanguage(nil), name = Trail.name(kind, lang)
    // A String, not a literal in the call: WidgetKit takes a literal there for a localization key, and a key with a
    // value written into it ("\(name): …") stops the extension as it starts. Every widget of the app then stays a grey
    // placeholder (the phone, 12 to 14 December 2026).
    let about: String = lang == .tr ? "\(name): dün gece alışılmış aralığının neresindeydi."
                                    : "\(name): where last night sat against your usual range."
    return StaticConfiguration(kind: id, provider: GlanceProvider()) { entry in
        MeasureWidgetView(entry: entry, kind: kind)
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    .contentMarginsDisabled()
}

struct HRVWidget: Widget {
    var body: some WidgetConfiguration { measureWidget(.hrv, id: "OpenLongevity.measure.hrv") }
}

struct SleepHRWidget: Widget {
    var body: some WidgetConfiguration { measureWidget(.sleepHR, id: "OpenLongevity.measure.sleepHR") }
}

struct RespirationWidget: Widget {
    var body: some WidgetConfiguration { measureWidget(.resp, id: "OpenLongevity.measure.resp") }
}

struct WristTempWidget: Widget {
    var body: some WidgetConfiguration { measureWidget(.wtemp, id: "OpenLongevity.measure.wtemp") }
}

// MARK: - Pieces

/// A measure as a row: its name, its word beside its mark, its line. Compact: all on one line. Its number too, when
/// the glance carries numbers (the person's choice in Settings).
struct MarkRow: View {
    let mark: Glance.Mark
    let lang: Language
    var compact = false

    var body: some View {
        let color = Theme.state(mark.side)
        if compact {
            HStack(spacing: 8) {
                Text(Trail.name(mark.kind, lang)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.label)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: mark.number == nil ? 92 : 84, alignment: .leading)
                MarkLine(from: mark.from, to: mark.to, dot: mark.dot, color: color, weight: 4).frame(height: 12)
                if let number = mark.number {
                    Text(number).font(.system(size: 12, weight: .light)).monospacedDigit().foregroundStyle(Theme.label)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 56, alignment: .trailing)
                }
                StateMark(side: mark.side).fill(color).frame(width: 8, height: 8)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(Trail.name(mark.kind, lang)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.label).lineLimit(1)
                    if let number = mark.number {
                        Text(number).font(.system(size: 13, weight: .light)).monospacedDigit().foregroundStyle(Theme.label)
                            .lineLimit(1).padding(.leading, 3)
                    }
                    Spacer(minLength: 4)
                    StateMark(side: mark.side).fill(color).frame(width: 7, height: 7)
                    Text(Trail.word(mark.kind, side: mark.side, lang)).font(.system(size: 12)).foregroundStyle(color)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                MarkLine(from: mark.from, to: mark.to, dot: mark.dot, color: color, weight: 4).frame(height: 10)
            }
        }
    }
}

// MARK: - Horizon

struct HorizonWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }
    var headline: String { g?.headline(lang) ?? (tr ? "Uygulamayı aç" : "Open the app") }
    var trail: [Double?] { g?.trail ?? [] }
    /// The band's light follows the night, as in the app: green inside the usual range, warm over it, cool under it.
    var tint: Color { Theme.state(g?.side ?? 0) }

    var body: some View {
        content.faceBackground {
            if family == .accessoryRectangular || family == .accessoryInline { Color.clear } else { NightBackground(tint: tint) }
        }
    }

    var kicker: some View { WidgetCaption(text: tr ? "Toparlanma" : "Recovery") }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text(headline).privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(headline).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                HorizonGlance(trail: trail).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .privacySensitive()
        case .systemLarge:
            VStack(alignment: .leading, spacing: 0) {
                kicker
                // The picture takes the room the six rows leave.
                HorizonGlance(trail: trail, tint: tint).frame(minHeight: 70, maxHeight: .infinity).padding(.horizontal, -16)
                Text(headline).font(.system(size: 24, design: .serif)).foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.6)
                VStack(spacing: 11) {
                    ForEach(g?.marks ?? [], id: \.kind) { MarkRow(mark: $0, lang: lang, compact: true) }
                }
                .padding(.top, 14)
                // The rows keep their size; the picture above gives way.
                .layoutPriority(1)
            }
            .padding(16)
            .privacySensitive()
        case .systemMedium:
            VStack(alignment: .leading, spacing: 0) {
                kicker
                HorizonGlance(trail: trail, tint: tint).frame(maxHeight: .infinity).padding(.horizontal, -16)
                Text(headline).font(.system(size: 22, design: .serif)).foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(16)
            .privacySensitive()
        default:
            VStack(alignment: .leading, spacing: 0) {
                kicker
                HorizonGlance(trail: Array(trail.suffix(7)), tint: tint).frame(maxHeight: .infinity).padding(.horizontal, -14)
                Text(headline).font(.system(size: 17, design: .serif)).foregroundStyle(Theme.label).lineLimit(2).minimumScaleFactor(0.7)
            }
            .padding(14)
            .privacySensitive()
        }
    }
}

// MARK: - Rows

struct RowsWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry
    /// The sleep and load rows only.
    let rest: Bool

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }

    var body: some View {
        let tr = lang == .tr, large = family == .systemLarge
        let marks = g?.marks ?? []
        let shown = rest ? Array(marks.suffix(2)) : (large ? marks : Array(marks.prefix(4)))
        VStack(alignment: .leading, spacing: 0) {
            Text(rest ? (tr ? "Uyku ve yük" : "Sleep and load") : (tr ? "Gecenin ölçüleri" : "The night's measures"))
                .font(.system(size: large ? 22 : 16, design: .serif)).foregroundStyle(Theme.label).lineLimit(1)
            if g == nil {
                Text(tr ? "Uygulamayı aç" : "Open the app").font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(.top, 6)
            }
            Spacer(minLength: 6)
            VStack(spacing: large ? 16 : (rest ? 14 : 9)) {
                ForEach(shown, id: \.kind) { MarkRow(mark: $0, lang: lang, compact: !large && !rest) }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .privacySensitive()
        .faceBackground { NightBackground() }
    }
}

// MARK: - One measure

struct MeasureWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry
    let kind: Trail.Measure.Kind

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var mark: Glance.Mark? { g?.mark(kind) }
    var name: String { Trail.name(kind, lang) }
    var word: String { g == nil ? (lang == .tr ? "Uygulamayı aç" : "Open the app") : Trail.word(kind, side: mark?.side, lang) }
    /// The word as a line of its own: "Alışılmışın üstünde".
    var sentence: String { word.prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + word.dropFirst() }

    /// A few letters for the lock screen's circle.
    var short: String {
        switch kind {
        case .hrv: return "HRV"
        case .sleepHR: return lang == .tr ? "Nabız" : "HR"
        case .resp: return lang == .tr ? "Sol." : "Resp"
        case .wtemp: return "°C"
        case .sleep: return lang == .tr ? "Uyku" : "Sleep"
        case .load: return lang == .tr ? "Yük" : "Load"
        }
    }

    var body: some View {
        content.faceBackground {
            if family == .systemSmall { NightBackground(tint: Theme.state(mark?.side ?? 0)) } else { Color.clear }
        }
    }

    @ViewBuilder var content: some View {
        let color = Theme.state(mark?.side)
        switch family {
        case .accessoryInline:
            Text(mark?.number.map { "\(name) \($0) · \(word)" } ?? "\(name): \(word)").privacySensitive()
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                RangeRing(from: mark?.from, to: mark?.to, dot: mark?.dot).padding(6)
                // The number in the ring when the person asked for numbers, a few letters otherwise.
                Text(mark?.value ?? short).font(.system(size: 12, weight: .bold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 14)
            }
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                // With a number the line is long in Turkish ("Bilek sıcaklığı · −0,1 °C"): it shrinks before it cuts.
                Text(mark?.number.map { "\(name) · \($0)" } ?? name)
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(sentence).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, weight: 4).frame(height: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    WidgetCaption(text: name)
                    Spacer(minLength: 4)
                    StateMark(side: mark?.side).fill(color).frame(width: 8, height: 8)
                }
                Spacer(minLength: 4)
                if let value = mark?.value {
                    // Numbers on: the number in front, its word under it.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        WidgetNumber(text: value, size: 36)
                        Text(mark?.unit ?? "").font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                    Text(sentence).font(.system(size: 13)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(sentence).font(.system(size: 19, design: .serif)).foregroundStyle(Theme.label).lineLimit(2).minimumScaleFactor(0.6)
                }
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, color: color, weight: 6).frame(height: 18).padding(.top, 10)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .privacySensitive()
        }
    }
}
