import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// These widgets show the glance the app wrote after its last update (Health cannot be read while the phone is
/// locked); only Steps reads Health itself, to stay current. Layout follows the design's widget page (B_Widgets).

// MARK: - Widgets

@main
struct OpenLongevityWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StepsWidget()
        SleepWidget()
        LoadWidget()
        HealthspanWidget()
        RangeWidgets().body
    }
}

/// Recovery on its own, the day at a glance, and the lock screen. The kind keeps the first widget's name.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity", provider: GlanceProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Bugün" : "Today")
        .description(tr ? "Toparlanma; orta boyda uyku ve yük de var." : "Recovery; the medium size adds sleep and load.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.sleep", provider: GlanceProvider()) { entry in
            SleepWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Uyku" : "Sleep")
        .description(tr ? "Dün gecenin uykusu, tipik gecene göre." : "Last night's sleep against your typical night.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct LoadWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.load", provider: GlanceProvider()) { entry in
            LoadWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Yük" : "Load")
        .description(tr ? "Son 7 günün yükü, gün gün." : "The last 7 days' load, day by day.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct HealthspanWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.healthspan", provider: GlanceProvider()) { entry in
            HealthspanWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Uzun vade" : "Healthspan")
        .description(tr ? "Body Age’in ve aralığı." : "Your Body Age and its range.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

// MARK: - Pieces

/// A widget's background: the card color with one soft glow.
struct WidgetGlow: View {
    let color: Color
    let center: UnitPoint
    let opacity: Double

    var body: some View {
        ZStack {
            Theme.card
            RadialGradient(colors: [color.opacity(opacity), color.opacity(0)], center: center, startRadius: 0, endRadius: 120)
        }
    }
}

struct WidgetCaption: View {
    let text: String
    let lang: Language

    var body: some View {
        Text(text.uppercased(with: Locale(identifier: lang.rawValue)))
            .font(.system(size: 10, weight: .bold))
            .tracking(0.5)
            .foregroundStyle(Theme.secondary)
    }
}

struct WidgetNumber: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .heavy))
            .monospacedDigit()
            .tracking(-1)
            .foregroundStyle(Theme.label)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
    }
}

// MARK: - Today (recovery)

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }
    var now: Int { LocalTime.seconds(entry.date) }
    var word: String { g?.word(lang) ?? (tr ? "Uygulamayı aç" : "Open the app") }

    var body: some View {
        content.containerBackground(for: .widget) { background }
    }

    @ViewBuilder var background: some View {
        switch family {
        case .systemSmall: WidgetGlow(color: Theme.accent, center: UnitPoint(x: 0.5, y: 0.75), opacity: 0.30)
        case .systemMedium: WidgetGlow(color: Theme.accent, center: UnitPoint(x: 0.15, y: 0.7), opacity: 0.22)
        default: Color.clear
        }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "circle.lefthalf.filled")) \(word)").privacySensitive()
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                GaugeRing(position: g?.recoveryPosition).padding(6)
                Image(systemName: "waveform.path.ecg").font(.system(size: 13, weight: .bold))
            }
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(tr ? "Toparlanma" : "Recovery").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(word).font(.system(size: 19, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7).privacySensitive()
                if let line = g?.scoresLine(lang) {
                    Text(line).font(.system(size: 12, weight: .semibold)).monospacedDigit().lineLimit(1).privacySensitive()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            medium
        default:
            small
        }
    }

    var small: some View {
        ZStack(alignment: .topLeading) {
            WidgetCaption(text: tr ? "Toparlanma" : "Recovery", lang: lang).padding([.leading, .top], 14)
            VStack(spacing: 0) {
                Spacer(minLength: 30)
                WidgetArc(position: g?.recoveryPosition, width: 10, dot: 7)
                    .frame(width: 112, height: 58)
                    .overlay(alignment: .bottom) {
                        Text(word)
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Theme.label)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 84)
                            .privacySensitive()
                    }
                Spacer(minLength: 6)
                Text(g?.updatedText(now: now, lang) ?? " ")
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity)
        }
    }

    var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                WidgetCaption(text: tr ? "Bugün" : "Today", lang: lang)
                Spacer()
                if let u = g?.updated {
                    Text(Format.clock(u)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            .padding(.bottom, 10)
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 4) {
                    WidgetArc(position: g?.recoveryPosition, width: 8, dot: 5.5)
                        .frame(width: 76, height: 40)
                    Text(word).font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.label)
                        .lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
                    Spacer(minLength: 0)
                    WidgetCaption(text: tr ? "Toparlanma" : "Recovery", lang: lang)
                }
                .frame(maxWidth: .infinity)
                divider
                column(value: g?.sleepText, detail: g?.typicalMinutes.map { (tr ? "tipik " : "typical ") + Format.hoursMinutes($0) },
                       caption: tr ? "Uyku" : "Sleep") {
                    SleepSpan(onset: g?.sleepOnset, wake: g?.sleepWake)
                }
                divider
                column(value: g?.loadText(lang), detail: g?.loadDetail(lang), caption: tr ? "Yük · 7 gün" : "Load · 7 days") {
                    LoadBars(days: g?.loadDays ?? [])
                }
            }
        }
        .padding(14)
    }

    var divider: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1).padding(.horizontal, 8)
    }

    func column<Graph: View>(value: String?, detail: String?, caption: String, @ViewBuilder graph: () -> Graph) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WidgetNumber(text: value ?? "–", size: 26).privacySensitive()
            Text(detail ?? " ").font(.system(size: 10)).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            graph().frame(height: 22).padding(.top, 4).privacySensitive()
            Spacer(minLength: 0)
            WidgetCaption(text: caption, lang: lang)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Last night from onset to wake: a line between the two times.
struct SleepSpan: View {
    let onset: Int?
    let wake: Int?

    var body: some View {
        VStack(spacing: 3) {
            Capsule()
                .fill(LinearGradient(colors: [Theme.sleep.opacity(0.5), Theme.sleep], startPoint: .leading, endPoint: .trailing))
                .frame(height: 6)
            HStack {
                Text(onset.map { Format.clock($0) } ?? "")
                Spacer()
                Text(wake.map { Format.clock($0) } ?? "")
            }
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
        }
        .opacity(onset == nil ? 0 : 1)
    }
}

// MARK: - Sleep

struct SleepWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }

    var body: some View {
        content.containerBackground(for: .widget) {
            if family == .systemSmall {
                WidgetGlow(color: Theme.sleep, center: UnitPoint(x: 0.15, y: 0.15), opacity: 0.24)
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "moon.fill").font(.system(size: 13, weight: .semibold))
                    Text(g?.sleepText ?? "–").font(.system(size: 17, weight: .heavy)).monospacedDigit().privacySensitive()
                }
            }
        case .accessoryRectangular:
            AccessoryLines(caption: lang == .tr ? "Uyku" : "Sleep", value: g?.sleepText, detail: g?.sleepDetail(lang))
        case .accessoryInline:
            Text("\(Image(systemName: "moon.fill")) \(g?.sleepText ?? "–")\(g?.sleepDetail(lang).map { " · " + $0 } ?? "")")
                .privacySensitive()
        default:
            VStack(alignment: .leading, spacing: 0) {
                WidgetCaption(text: lang == .tr ? "Uyku" : "Sleep", lang: lang)
                WidgetNumber(text: g?.sleepText ?? "–", size: 38).padding(.top, 6).privacySensitive()
                Text(g?.sleepDetail(lang) ?? " ").font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
                Spacer(minLength: 0)
                SleepSpan(onset: g?.sleepOnset, wake: g?.sleepWake).privacySensitive()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Load

struct LoadWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "flame.fill").font(.system(size: 13, weight: .semibold))
                    Text(g?.loadText(lang) ?? "–").font(.system(size: 17, weight: .heavy)).monospacedDigit()
                        .minimumScaleFactor(0.6).privacySensitive()
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            AccessoryLines(caption: lang == .tr ? "Yük · 7 gün" : "Load · 7 days", value: g?.loadText(lang), detail: g?.loadDetail(lang))
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Text("\(Image(systemName: "flame.fill")) \(lang == .tr ? "Yük" : "Load") \(g?.loadText(lang) ?? "–")\(g?.loadDetail(lang).map { " · " + $0 } ?? "")")
                .privacySensitive()
                .containerBackground(for: .widget) { Color.clear }
        default:
            small
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetCaption(text: lang == .tr ? "Yük · 7 gün" : "Load · 7 days", lang: lang)
            WidgetNumber(text: g?.loadText(lang) ?? "–", size: 38).padding(.top, 6).privacySensitive()
            Text(g?.loadDetail(lang) ?? " ").font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
            Spacer(minLength: 6)
            LoadBars(days: g?.loadDays ?? []).frame(height: 30).privacySensitive()
            if let labels = g?.loadDayLabels(lang) {
                HStack {
                    Text(labels.first)
                    Spacer()
                    Text(labels.last)
                }
                .font(.system(size: 10)).foregroundStyle(Theme.secondary)
                .padding(.top, 4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { WidgetGlow(color: Theme.load, center: UnitPoint(x: 0.15, y: 0.15), opacity: 0.26) }
    }
}

// MARK: - Healthspan

struct HealthspanWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }

    var body: some View {
        let text = g?.healthAgeText(lang)
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "hourglass").font(.system(size: 12, weight: .semibold))
                    Text(text?.value ?? "–").font(.system(size: 16, weight: .heavy)).monospacedDigit()
                        .minimumScaleFactor(0.6).privacySensitive()
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            AccessoryLines(caption: tr ? "Uzun vade" : "Healthspan", value: text.map { $0.value + " " + $0.label }, detail: text?.range)
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Text("\(Image(systemName: "hourglass")) \(text.map { $0.label + " " + $0.value } ?? (tr ? "Uzun vade" : "Healthspan"))")
                .privacySensitive()
                .containerBackground(for: .widget) { Color.clear }
        default:
            small(text)
        }
    }

    func small(_ text: (value: String, label: String, range: String?)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetCaption(text: tr ? "Uzun vade" : "Healthspan", lang: lang)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                WidgetNumber(text: text?.value ?? "–", size: 38)
                Text(text?.label ?? HealthspanPage.bodyAge)
                    .font(.system(size: 12, weight: .heavy)).foregroundStyle(Theme.label)
                    .lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(.top, 6)
            .privacySensitive()
            Text(text?.range ?? " ").font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary).privacySensitive()
            Spacer(minLength: 6)
            HealthAxis(axis: g?.healthAxis).frame(height: 20).privacySensitive()
            HStack {
                Text(tr ? "lehine" : "in favor")
                Spacer()
                Text(tr ? "aleyhine" : "against")
            }
            .font(.system(size: 10)).foregroundStyle(Theme.secondary)
            .padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { WidgetGlow(color: Theme.accent, center: UnitPoint(x: 0.15, y: 0.15), opacity: 0.22) }
    }
}

/// The lock screen's rectangle: a caption, the value, one line under it.
struct AccessoryLines: View {
    let caption: String
    let value: String?
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            Text(value ?? "–").font(.system(size: 21, weight: .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .privacySensitive()
            if let detail {
                Text(detail).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The ±4-year axis: in favor to the left; the range as a band, the estimate as a dot.
struct HealthAxis: View {
    let axis: (estimate: Double, low: Double, high: Double)?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, mid = geo.size.height / 2
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.35), Color(hex: 0x252936), Theme.attention.opacity(0.3)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 6)
                    .position(x: w / 2, y: mid)
                Rectangle().fill(Color.white.opacity(0.5)).frame(width: 2, height: 18).position(x: w / 2, y: mid)
                if let a = axis {
                    let lo = min(a.low, a.high), hi = max(a.low, a.high)
                    Capsule().fill(Theme.accentLight.opacity(0.7))
                        .frame(width: max((hi - lo) * w, 12), height: 12)
                        .position(x: (lo + hi) / 2 * w, y: mid)
                    Circle().fill(Color.white)
                        .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                        .frame(width: 14, height: 14)
                        .shadow(color: .white.opacity(0.8), radius: 5)
                        .position(x: a.estimate * w, y: mid)
                }
            }
        }
    }
}
