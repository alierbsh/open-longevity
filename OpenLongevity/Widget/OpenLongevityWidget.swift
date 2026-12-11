import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// These widgets show the glance the app wrote after its last update (Health cannot be read while the phone is
/// locked); only Steps reads Health itself, to stay current. They look like the app: the night, a small line saying
/// what the widget is about, a serif sentence, light numerals, and colour only for a value against its own range.

// MARK: - Widgets

/// The day in short, and the lock screen. The kind keeps the first widget's name.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity", provider: GlanceProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName(tr ? "Bugün" : "Today")
        .description(tr ? "Günün özeti: toparlanma, uyku ve yük." : "The day in short: recovery, sleep and load.")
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
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct HealthspanWidget: Widget {
    var body: some WidgetConfiguration {
        let tr = widgetLanguage(nil) == .tr
        return StaticConfiguration(kind: "OpenLongevity.healthspan", provider: GlanceProvider()) { entry in
            HealthspanWidgetView(entry: entry)
        }
        .configurationDisplayName(HealthspanPage.bodyAge)
        .description(tr ? "Body Age’in ve aralığı; orta boyda yılların halka halka." : "Your Body Age and its range; the medium size draws your years as rings.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

// MARK: - Pieces

/// The night behind every widget, a little lighter towards the top in the colour of the state.
struct NightBackground: View {
    var tint: Color = Theme.usual

    var body: some View {
        ZStack {
            Theme.night
            LinearGradient(colors: [tint.opacity(0.12), tint.opacity(0)], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The small line over a widget's content: what it is about.
struct WidgetCaption: View {
    let text: String

    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
    }
}

/// A widget's number: large and light, like the app's.
struct WidgetNumber: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .light))
            .monospacedDigit()
            .tracking(-0.5)
            .foregroundStyle(Theme.label)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
    }
}

/// Seven days as bars on one scale from zero; today, still going, is the bright one.
struct DayBars: View {
    let days: [Double?]

    var body: some View {
        GeometryReader { g in
            let top = max(days.compactMap { $0 }.max() ?? 1, 1)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(days.indices, id: \.self) { i in
                    UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 1.5, bottomTrailingRadius: 1.5, topTrailingRadius: 3)
                        .fill(i == days.count - 1 ? Theme.label : Theme.soft.opacity(0.34))
                        .frame(height: max(g.size.height * (days[i] ?? 0) / top, days[i] == nil ? 0 : 2))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

// MARK: - Today

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }
    var now: Int { LocalTime.seconds(entry.date) }
    var word: String { g?.word(lang) ?? (tr ? "Uygulamayı aç" : "Open the app") }
    var headline: String { g?.headline(lang) ?? (tr ? "Uygulamayı aç" : "Open the app") }

    var body: some View {
        content.faceBackground {
            switch family {
            case .systemSmall, .systemMedium: NightBackground(tint: Theme.state(g?.side ?? 0))
            default: Color.clear
            }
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

    /// The sentence, then last night's sleep and the week's load as two plain lines.
    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                WidgetCaption(text: tr ? "Bugün" : "Today")
                Spacer(minLength: 4)
                if let u = g?.updated {
                    Text(Format.clock(u)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            Spacer(minLength: 4)
            Text(headline)
                .font(.system(size: 19, design: .serif))
                .foregroundStyle(Theme.label)
                .lineLimit(2).minimumScaleFactor(0.7)
                .layoutPriority(1)
                .privacySensitive()
            Spacer(minLength: 6)
            VStack(spacing: 5) {
                score(tr ? "Uyku" : "Sleep", g?.sleepText)
                score(tr ? "Yük" : "Load", g?.loadText(lang))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func score(_ name: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            Spacer(minLength: 4)
            Text(value ?? "–").font(.system(size: 15)).monospacedDigit().foregroundStyle(Theme.label).privacySensitive()
        }
    }

    /// The sentence on the left; sleep and load on the right, each with its place against its own range.
    var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                WidgetCaption(text: tr ? "Bugün" : "Today")
                Spacer(minLength: 4)
                Text(headline)
                    .font(.system(size: 22, design: .serif))
                    .foregroundStyle(Theme.label)
                    .lineLimit(3).minimumScaleFactor(0.7)
                    .layoutPriority(1)
                    .privacySensitive()
                Spacer(minLength: 4)
                Text(g?.updatedText(now: now, lang) ?? " ")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(Theme.hair).frame(width: 1)
            VStack(spacing: 12) {
                line(tr ? "Uyku" : "Sleep", g?.sleepText, g?.mark(.sleep))
                line(tr ? "Yük" : "Load", g?.loadText(lang), g?.mark(.load))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
    }

    func line(_ name: String, _ value: String?, _ mark: Glance.Mark?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 4)
                WidgetNumber(text: value ?? "–", size: 24).privacySensitive()
            }
            MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, color: Theme.state(mark?.side), weight: 4)
                .frame(height: 10)
                .privacySensitive()
        }
    }
}

/// Last night from onset to wake: a line between the two times, in the colour of the night against the typical one.
struct SleepSpan: View {
    let onset: Int?
    let wake: Int?
    var color: Color = Theme.usual

    var body: some View {
        VStack(spacing: 4) {
            Capsule()
                .fill(LinearGradient(colors: [color.opacity(0.35), color], startPoint: .leading, endPoint: .trailing))
                .frame(height: 5)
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
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var mark: Glance.Mark? { g?.mark(.sleep) }

    var body: some View {
        content.faceBackground {
            if family == .systemSmall {
                NightBackground(tint: Theme.state(mark?.side ?? 0))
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
                WidgetCaption(text: lang == .tr ? "Uyku" : "Sleep")
                WidgetNumber(text: g?.sleepText ?? "–", size: 40).padding(.top, 4).privacySensitive()
                Text(g?.sleepDetail(lang) ?? " ").font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
                Spacer(minLength: 0)
                SleepSpan(onset: g?.sleepOnset, wake: g?.sleepWake, color: Theme.state(mark?.side ?? 0)).privacySensitive()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Load

struct LoadWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var mark: Glance.Mark? { g?.mark(.load) }
    var caption: String { lang == .tr ? "7 günlük yük" : "7-day load" }

    var body: some View {
        content.faceBackground {
            switch family {
            case .systemSmall, .systemMedium: NightBackground(tint: Theme.state(mark?.side ?? 0))
            default: Color.clear
            }
        }
    }

    @ViewBuilder var content: some View {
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
        case .accessoryRectangular:
            AccessoryLines(caption: caption, value: g?.loadText(lang), detail: g?.loadDetail(lang))
        case .accessoryInline:
            Text("\(Image(systemName: "flame.fill")) \(lang == .tr ? "Yük" : "Load") \(g?.loadText(lang) ?? "–")\(g?.loadDetail(lang).map { " · " + $0 } ?? "")")
                .privacySensitive()
        case .systemMedium:
            medium
        default:
            small
        }
    }

    var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetCaption(text: caption)
            WidgetNumber(text: g?.loadText(lang) ?? "–", size: 40).padding(.top, 4).privacySensitive()
            Text(g?.loadDetail(lang) ?? " ").font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
        }
    }

    @ViewBuilder var dayLabels: some View {
        if let labels = g?.loadDayLabels(lang) {
            HStack {
                Text(labels.first)
                Spacer()
                Text(labels.last)
            }
            .font(.system(size: 10)).foregroundStyle(Theme.secondary)
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
            Spacer(minLength: 6)
            DayBars(days: g?.loadDays ?? []).frame(height: 30).privacySensitive()
            dayLabels.padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The number and where the week sits against the usual one; the seven days beside it.
    var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                summary
                Spacer(minLength: 6)
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, color: Theme.state(mark?.side), weight: 5)
                    .frame(height: 12)
                    .privacySensitive()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(spacing: 0) {
                DayBars(days: g?.loadDays ?? []).privacySensitive()
                dayLabels.padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
    }
}

// MARK: - Body Age

struct HealthspanWidgetView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.shownFamily) private var shownFamily
    let entry: GlanceEntry

    var family: WidgetFamily { shownFamily ?? widgetFamily }
    var g: Glance? { entry.glance }
    var lang: Language { widgetLanguage(g) }
    var tr: Bool { lang == .tr }
    var text: (value: String, label: String, range: String?)? { g?.healthAgeText(lang) }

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
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "hourglass").font(.system(size: 12, weight: .semibold))
                    Text(text?.value ?? "–").font(.system(size: 16, weight: .heavy)).monospacedDigit()
                        .minimumScaleFactor(0.6).privacySensitive()
                }
            }
        case .accessoryRectangular:
            AccessoryLines(caption: HealthspanPage.bodyAge, value: text?.value, detail: text?.range)
        case .accessoryInline:
            Text("\(Image(systemName: "hourglass")) \(HealthspanPage.bodyAge) \(text?.value ?? "–")").privacySensitive()
        case .systemMedium:
            medium
        default:
            small
        }
    }

    var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetCaption(text: HealthspanPage.bodyAge)
            WidgetNumber(text: text?.value ?? "–", size: 40).padding(.top, 4).privacySensitive()
            Text(text?.range ?? " ").font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
            Spacer(minLength: 6)
            HealthAxis(axis: g?.healthAxis).frame(height: 14).privacySensitive()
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
    }

    /// The number and how it stands against the person's age; their years as rings beside it.
    var medium: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                summary
                Spacer(minLength: 4)
                Text(g?.healthAgeStand(lang) ?? (g == nil ? (tr ? "Uygulamayı aç" : "Open the app") : (tr ? "Henüz bir tahmin yok" : "No estimate yet")))
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Theme.label)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .privacySensitive()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            RingsGlance(rings: g?.rings(lang))
                .frame(width: 148)
                .frame(maxHeight: .infinity)
                .privacySensitive()
        }
        .padding(16)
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

/// The ±4-year axis: in favor to the left, the person's own age the tick in the middle; the range as a band, the
/// estimate as a dot.
struct HealthAxis: View {
    let axis: (estimate: Double, low: Double, high: Double)?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, mid = geo.size.height / 2
            ZStack {
                Capsule().fill(Theme.track).frame(width: w, height: 2).position(x: w / 2, y: mid)
                Rectangle().fill(Theme.soft.opacity(0.7)).frame(width: 1.5, height: geo.size.height).position(x: w / 2, y: mid)
                if let a = axis {
                    let lo = min(a.low, a.high), hi = max(a.low, a.high)
                    Capsule().fill(Theme.usual.opacity(0.6))
                        .frame(width: max((hi - lo) * w, 8), height: 6)
                        .position(x: (lo + hi) / 2 * w, y: mid)
                    Circle().fill(.white)
                        .frame(width: 9, height: 9)
                        .position(x: min(max(a.estimate * w, 5), w - 5), y: mid)
                }
            }
        }
    }
}

/// The person's years as arcs around one centre, like the app's Healthspan picture: one arc a year, the decades
/// brighter, the dashed arc their age, the bright one Body Age with its range as a haze. Drawn flat: a widget is a
/// still picture.
struct RingsGlance: View {
    let rings: HealthspanPage.Rings?

    var body: some View {
        Canvas { context, size in
            guard let rings else { return }
            let w = Double(size.width), h = Double(size.height)
            // A half disc standing on the bottom edge.
            let outer = min(w / 2, h - 2) - 1
            let centre = CGPoint(x: w / 2, y: h - 1)
            func arc(_ radius: Double) -> Path {
                var p = Path()
                p.addArc(center: centre, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                return p
            }
            for year in stride(from: 1, to: min(rings.age, HealthspanPage.Rings.oldest), by: 1) {
                let decade = year % 10 == 0
                context.stroke(arc(outer * rings.radius(Double(year))), with: .color(Theme.soft.opacity(decade ? 0.62 : 0.26)),
                               lineWidth: decade ? 1 : 0.8)
            }
            if let estimate = rings.body {
                if let low = rings.low, let high = rings.high, high > low {
                    let inner = outer * rings.radius(low), far = outer * rings.radius(high)
                    context.stroke(arc((inner + far) / 2), with: .color(Theme.usual.opacity(0.26)), lineWidth: max(far - inner, 2))
                }
                let at = outer * rings.radius(estimate)
                context.stroke(arc(at), with: .color(Theme.usual.opacity(0.22)), lineWidth: 7)
                context.stroke(arc(at), with: .color(Theme.usual), lineWidth: 2.2)
            }
            // The age goes on last: beside a Body Age close to it, the dashes still show.
            context.stroke(arc(outer * rings.radius(Double(rings.age))), with: .color(Theme.label),
                           style: StrokeStyle(lineWidth: 1.3, dash: [3, 4]))
            // The ground the rings stand on.
            var ground = Path()
            ground.move(to: CGPoint(x: 0, y: h - 0.5))
            ground.addLine(to: CGPoint(x: w, y: h - 0.5))
            context.stroke(ground, with: .color(Theme.soft.opacity(0.3)), lineWidth: 1)
        }
    }
}
