import Engine
import Presentation
import SwiftUI

/// The pages behind Today's cards (designs B_Recovery, B_Sleep, B_Load, B_Daytime, B_Vitals).
enum DetailKind: Hashable {
    case recovery, sleep, load, daytime, vitals
}

struct DetailView: View {
    @EnvironmentObject var model: AppModel
    let kind: DetailKind

    var body: some View {
        if let details = model.shownDetails, let today = model.shownToday {
            switch kind {
            case .recovery: RecoveryDetailView(d: details.recovery, hero: today.hero)
            case .sleep: SleepDetailView(d: details.sleep)
            case .load: LoadDetailView(d: details.load)
            case .daytime: DaytimeDetailView(d: details.daytime)
            case .vitals: VitalsDetailView(d: details.vitals)
            }
        } else {
            ProgressView()
        }
    }
}

/// A pushed page: the system back button, the date as the bar's title with the day pill beside it, then a line
/// and a big title.
struct DetailScreen<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let subtitle: String
    let date: String?
    @ViewBuilder let content: () -> Content
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(subtitle).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                        .contentTransition(.numericText())
                    Text(title).scaledFont(34, design: .serif).foregroundStyle(Theme.label)
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            // Another day from the pill: numbers roll, charts move to their new shape.
            .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: date)
        }
        .scrollPosition($position)
        .task {
            // The README's pictures of a page's lower cards.
            if let y = ScreenshotMode.scroll {
                try? await Task.sleep(for: .seconds(1.5))
                position.scrollTo(y: y)
            }
        }
        .background(ScreenBackground())
        .navigationTitle(date ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // The tab's own page hides the bar; this page keeps it for the back button and the swipe back.
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            // The day pill (design): earlier and later days; the bar gives it its glass.
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { model.step(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(!model.canGoBack)
                    .accessibilityLabel(model.tr ? "Önceki gün" : "Previous day")
                if model.shownDay != nil {
                    Button(model.tr ? "Bugün" : "Today") { model.showDay(nil) }
                        .accessibilityLabel(model.tr ? "Bugüne dön" : "Back to today")
                }
                Button { model.step(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(!model.canGoForward)
                    .accessibilityLabel(model.tr ? "Sonraki gün" : "Next day")
            }
        }
    }
}

// MARK: - Shared pieces

struct Note: View {
    let text: String

    var body: some View {
        Text(text)
            .scaledFont(13)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Legend: View {
    let items: [(Color, String)]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(items[i].0).frame(width: 10, height: 10)
                    Text(items[i].1).scaledFont(11).foregroundStyle(Theme.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct FactsRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let facts: [Details.Fact]

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            ForEach(facts.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    Text(facts[i].value).scaledFont(19, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    Text(facts[i].label).scaledFont(12).foregroundStyle(Theme.secondary).lineLimit(2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct HowCard: View {
    let title: String
    let text: String

    var body: some View {
        DesignCard {
            Caption(text: title)
            Text(text).scaledFont(15).foregroundStyle(Theme.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A value on one scale, the way Today's rows draw a range: thin all the way, thick and green over the usual band,
/// the value as a dot ringed in the colour of its side.
struct ScaleBar: View {
    let value: Double?
    let band: [Double]?
    var labels: [String] = []

    /// Under the band, inside it, over it.
    var side: Int? {
        guard let v = value, let b = band, b.count == 2 else { return nil }
        return v > b[1] ? 1 : (v < b[0] ? -1 : 0)
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track).frame(height: 2)
                    if let b = band, b.count == 2 {
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.usual.opacity(0.95), Theme.usual.opacity(0.62)], startPoint: .top, endPoint: .bottom))
                            .frame(width: max((b[1] - b[0]) * w, 4), height: 7)
                            .offset(x: b[0] * w)
                    }
                    if let v = value {
                        Circle().fill(.white)
                            .overlay(Circle().stroke(Theme.state(side ?? 0), lineWidth: 2).padding(-4))
                            .frame(width: 11, height: 11)
                            .offset(x: min(max(v, 0), 1) * w - 5.5)
                    }
                }
                .frame(height: 20)
            }
            .frame(height: 20)
            if !labels.isEmpty {
                HStack {
                    ForEach(labels.indices, id: \.self) { i in
                        Text(labels[i]).scaledFont(11).foregroundStyle(Theme.secondary)
                        if i < labels.count - 1 { Spacer() }
                    }
                }
            }
        }
        // The value and its range are written beside the bar; the bar only draws them.
        .accessibilityHidden(true)
    }
}

/// A short series over its usual band: dots outside the band warm over it and cool under it, the last one white.
/// Touch and hold to read.
struct BandSeries: View {
    let series: Details.Series
    var mean: [Double?]? = nil
    var dots = true
    var title = ""
    var summary: String? = nil

    static func x(_ i: Int, count n: Int, width w: CGFloat) -> CGFloat { 4 + Double(i) * (w - 8) / Double(max(n - 1, 1)) }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let n = series.points.count
            let x = { (i: Int) -> Double in Double(Self.x(i, count: n, width: w)) }
            let y = { (v: Double) -> Double in 4 + (1 - v) * (h - 8) }
            ZStack(alignment: .topLeading) {
                if let lo = series.bandLow, let hi = series.bandHigh {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.usual.opacity(0.22))
                        .frame(width: w, height: max(y(lo) - y(hi), 2))
                        .offset(y: y(hi))
                }
                Self.line(mean ?? series.points, x: x, y: y)
                    .stroke(mean == nil ? Theme.soft.opacity(0.7) : Theme.label,
                            style: StrokeStyle(lineWidth: mean == nil ? 1.5 : 2, lineCap: .round, lineJoin: .round))
                if dots {
                    ForEach(0..<n, id: \.self) { i in
                        if let v = series.points[i] {
                            let out = i < series.outside.count && series.outside[i]
                            let last = i == n - 1
                            // Outside the band: warm over it, cool under it, as everywhere.
                            let over = series.bandHigh.map { v > $0 } ?? true
                            Circle()
                                .fill(last ? Color.white : (out ? (over ? Theme.above : Theme.below) : Theme.soft.opacity(0.85)))
                                .frame(width: last ? 8 : 5, height: last ? 8 : 5)
                                .position(x: x(i), y: y(v))
                        }
                    }
                }
            }
        }
        .scrubbing(count: series.points.count, x: { i, w in Self.x(i, count: series.points.count, width: w) },
                   tip: { series.tip($0) })
        .chartAccessibility(title, summary ?? series.summary, points: series.spokenPoints)
    }

    static func line(_ points: [Double?], x: (Int) -> Double, y: (Double) -> Double) -> Path {
        Path { p in
            var started = false
            for (i, v) in points.enumerated() {
                guard let v else { started = false; continue }
                let pt = CGPoint(x: x(i), y: y(v))
                if started { p.addLine(to: pt) } else { p.move(to: pt); started = true }
            }
        }
    }
}

// MARK: - Recovery

/// The night on the −3…3 scale as a line, the way Today's rows draw a range: the usual range thick and bright, the
/// near zone fainter beside it, the night as a dot. While the range is still forming it is dashed; without data only
/// the line is there.
struct PositionLine: View {
    let position: Double?
    var style: ArcStyle = .normal

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, y = g.size.height / 2
            let x = { (p: Double) in (min(max(p, -3), 3) + 3) / 6 * w }
            ZStack {
                Capsule().fill(Theme.track).frame(width: w, height: 2).position(x: w / 2, y: y)
                switch style {
                case .normal:
                    Capsule().fill(Theme.usual.opacity(0.32)).frame(width: x(2) - x(-2), height: 5).position(x: w / 2, y: y)
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.usual.opacity(0.95), Theme.usual.opacity(0.62)], startPoint: .top, endPoint: .bottom))
                        .frame(width: x(1) - x(-1), height: 7)
                        .position(x: w / 2, y: y)
                case .calibrating:
                    Path { p in
                        p.move(to: CGPoint(x: x(-1), y: y))
                        p.addLine(to: CGPoint(x: x(1), y: y))
                    }
                    .stroke(Theme.usual.opacity(0.85), style: StrokeStyle(lineWidth: 7, dash: [7, 6]))
                case .empty:
                    EmptyView()
                }
                if let position {
                    // Ringed in the colour of its side: inside the usual range, over it, under it.
                    Circle().fill(.white)
                        .overlay(Circle().stroke(Theme.state(position > 1 ? 1 : (position < -1 ? -1 : 0)), lineWidth: 2).padding(-4))
                        .frame(width: 11, height: 11)
                        .position(x: x(position), y: y)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct RecoveryDetailView: View {
    let d: Details.RecoveryDetail
    let hero: Today.Hero

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard {
                // The night as a word and a place on one line: the usual range thick, the near zone beside it.
                Text(d.word).scaledFont(30, design: .serif).foregroundStyle(Theme.label)
                    .contentTransition(.opacity)
                Text(d.evidence).scaledFont(14).foregroundStyle(Theme.soft).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                PositionLine(position: d.position, style: d.progress != nil ? .calibrating : (d.position == nil ? .empty : .normal))
                    .frame(height: 22)
                    .padding(.top, 14)
                HStack {
                    Text(hero.below)
                    Spacer()
                    Text(hero.above)
                }
                .scaledFont(11).foregroundStyle(Theme.secondary)
                .padding(.top, 2)
                .accessibilityHidden(true)
                if let n = d.progress {
                    CalibrationDots(done: n, text: nil).padding(.top, 10)
                }
                if d.legend.count == 3 {
                    Legend(items: [(Theme.usual, d.legend[0]), (Theme.usual.opacity(0.32), d.legend[1]), (Theme.track, d.legend[2])])
                        .padding(.top, 10)
                }
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            DesignCard {
                HStack {
                    Caption(text: d.inputsTitle)
                    Spacer()
                    Legend(items: [(Theme.usual.opacity(0.4), d.inputsLegend)])
                }
                ForEach(d.inputs.indices, id: \.self) { i in
                    InputRowView(row: d.inputs[i], title: d.inputs[i].name + " · " + d.inputsTitle).padding(.top, 12)
                    if i < d.inputs.count - 1 { Divider().overlay(Theme.line).padding(.top, 10) }
                }
                Note(text: d.inputsNote).padding(.top, 10)
            }
            if let night = d.night {
                DesignCard {
                    HStack {
                        Caption(text: d.nightTitle)
                        Spacer()
                        if d.nightLegend.count == 2 {
                            Legend(items: [(Theme.label, d.nightLegend[0]), (Theme.sleep.opacity(0.5), d.nightLegend[1])])
                        }
                    }
                    Text(night.summary).scaledFont(15).foregroundStyle(Theme.soft).padding(.top, 8)
                        .contentTransition(.numericText())
                    NightCurveView(curve: night, title: d.nightTitle).frame(height: 130).padding(.top, 8)
                }
            }
            DesignCard {
                Caption(text: d.contextTitle)
                Text(d.sleepName).scaledFont(15, .semibold).foregroundStyle(Theme.label).padding(.top, 8)
                Text(d.sleepSentence).scaledFont(14).foregroundStyle(Theme.soft).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                SleepBars(bars: d.sleepBars, typical: d.sleepTypical, labels: d.dayLabels, tips: d.sleepTips ?? [],
                          title: d.sleepName, summary: d.sleepSentence)
                    .frame(height: 86)
                    .padding(.top, 10)
                if let chart = d.eveningChart {
                    // Design B_Recovery: the evening before last night against the usual evening.
                    Text(d.eveningName).scaledFont(15, .semibold).foregroundStyle(Theme.label).padding(.top, 12)
                    Text(chart.sentence).scaledFont(14).foregroundStyle(Theme.soft).padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let legend = chart.legend, legend.count == 3, chart.level != nil {
                        Legend(items: [(Theme.label, legend[0]), (Theme.label.opacity(0.35), legend[1]),
                                       (Theme.usual.opacity(0.4), legend[2])])
                            .padding(.top, 8)
                    }
                    EveningChartView(chart: chart, title: d.eveningName).frame(height: 96).padding(.top, 8)
                } else if let evening = d.evening {
                    Text(d.eveningName).scaledFont(15, .semibold).foregroundStyle(Theme.label).padding(.top, 12)
                    Text(evening).scaledFont(14).foregroundStyle(Theme.soft).padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Note(text: d.contextNote).padding(.top, 10)
            }
            DesignCard {
                HStack {
                    Caption(text: d.monthTitle)
                    Spacer()
                    if d.monthLegend.count == 2 {
                        Legend(items: [(Theme.label, d.monthLegend[0]), (Theme.usual.opacity(0.4), d.monthLegend[1])])
                    }
                }
                BandSeries(series: d.month, mean: d.monthMean, title: d.monthTitle, summary: d.monthSummary)
                    .frame(height: 110).padding(.top, 10)
                Note(text: d.monthNote).padding(.top, 8)
            }
            HowCard(title: d.howTitle, text: d.how)
        }
    }
}

struct InputRowView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: Details.InputRow
    var title = ""

    /// Where the newest night sits against the band: under it, inside it, over it.
    var side: Int? {
        guard let v = row.series.points.last ?? nil, let lo = row.series.bandLow, let hi = row.series.bandHigh else { return nil }
        return v > hi ? 1 : (v < lo ? -1 : 0)
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                  : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).scaledFont(13, .semibold).foregroundStyle(Theme.label)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(row.value ?? "–").scaledFont(24, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    Text(row.unit).scaledFont(11).foregroundStyle(Theme.secondary)
                }
                if let range = row.range {
                    Text(range).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1)
                }
                if let tag = row.tag {
                    HStack(spacing: 5) {
                        StateMark(side: side).fill(Theme.state(side)).frame(width: 7, height: 7)
                        Text(tag).scaledFont(12).foregroundStyle(Theme.state(side))
                    }
                    .padding(.top, 2)
                }
            }
            .frame(width: typeSize.isAccessibilitySize ? nil : 112, alignment: .leading)
            .accessibilityElement(children: .combine)
            BandSeries(series: row.series, title: title).frame(height: 62)
        }
    }
}

/// Heart rate through the night in 5-minute medians over the deep-sleep stretches.
struct NightCurveView: View {
    let curve: Details.NightCurve
    var title = ""

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            ZStack(alignment: .topLeading) {
                ForEach(curve.deep.indices, id: \.self) { i in
                    let s = curve.deep[i]
                    let a = min(max(s[0], 0), 1), b = min(max(s[1], 0), 1)
                    RoundedRectangle(cornerRadius: 3).fill(Theme.sleep.opacity(0.22))
                        .frame(width: max((b - a) * w, 1), height: h)
                        .offset(x: a * w)
                }
                Path { p in
                    for (i, pt) in curve.points.enumerated() where pt.count == 2 {
                        let q = CGPoint(x: min(max(pt[0], 0), 1) * w, y: 4 + (1 - pt[1]) * (h - 8))
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                }
                .stroke(Theme.label, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                Text(curve.onset).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                    .position(x: 16, y: h + 10)
                Text(curve.wake).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                    .position(x: w - 16, y: h + 10)
            }
        }
        .chartTextLimit()
        .scrubbing(count: curve.points.count, x: { i, w in
            curve.points[i].count == 2 ? min(max(curve.points[i][0], 0), 1) * w : nil
        }, tip: { i in
            guard let tips = curve.tips, i < tips.count else { return nil }
            return tips[i]
        })
        .chartAccessibility(title, curve.summary, points: curve.points.indices.compactMap { i in
            guard let tips = curve.tips, i < tips.count, curve.points[i].count == 2 else { return nil }
            return (tips[i], curve.points[i][1])
        })
    }
}

/// Heart rate at rest through the 4 hours before sleep: every 15 minutes faintly, the evening as a whole (its
/// median) as the bold line, over the band of usual evenings; sleep starts at the right edge.
struct EveningChartView: View {
    let chart: Details.EveningChart
    var title = ""

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            let y = { (v: Double) in 4 + (1 - v) * (h - 8) }
            ZStack(alignment: .topLeading) {
                if let lo = chart.bandLow, let hi = chart.bandHigh {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.usual.opacity(0.22))
                        .frame(width: w, height: max(y(lo) - y(hi), 2))
                        .offset(y: y(hi))
                }
                Path { p in
                    for (i, pt) in chart.points.enumerated() where pt.count == 2 {
                        let q = CGPoint(x: pt[0] * w, y: y(pt[1]))
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                }
                .stroke(Theme.label.opacity(chart.level == nil ? 1 : 0.35),
                        style: StrokeStyle(lineWidth: chart.level == nil ? 2 : 1.5, lineCap: .round, lineJoin: .round))
                if let level = chart.level {
                    Capsule().fill(Theme.label).frame(width: w - 4, height: 2.5).offset(x: 1, y: y(level) - 1.25)
                }
                // Sleep begins at the right edge.
                Rectangle().fill(Theme.sleep.opacity(0.7)).frame(width: 2, height: h).offset(x: w - 1)
                if chart.labels.count == 3 {
                    Text(chart.labels[0]).position(x: 16, y: h + 10)
                    Text(chart.labels[1]).position(x: w / 2, y: h + 10)
                    Text(chart.labels[2] + " " + chart.sleep).fixedSize().frame(width: w, alignment: .trailing).offset(y: h + 3)
                }
            }
            .scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
        }
        .chartTextLimit()
        .scrubbing(count: chart.points.count, x: { i, w in chart.points[i].count == 2 ? chart.points[i][0] * w : nil },
                   tip: { i in i < chart.tips.count ? chart.tips[i] : nil })
        .chartAccessibility(title, chart.sentence, points: chart.points.indices.compactMap { i in
            guard i < chart.tips.count, chart.points[i].count == 2 else { return nil }
            return (chart.tips[i], chart.points[i][1])
        })
    }
}

/// Today's load as a running total from midnight, today's range as a band, the update as a dashed line.
struct BuildUpChart: View {
    let chart: Details.LoadBuildUp
    var title = ""

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            let y = { (v: Double) in 2 + (1 - v) * (h - 4) }
            let line = chart.points.filter { $0.count == 2 }.map { CGPoint(x: $0[0] * w, y: y($0[1])) }
            ZStack(alignment: .topLeading) {
                if let lo = chart.bandLow, let hi = chart.bandHigh {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.usual.opacity(0.22))
                        .frame(width: w, height: max(y(lo) - y(hi), 2))
                        .offset(y: y(hi))
                }
                if let last = line.last, let first = line.first {
                    Path { p in
                        // One outline: down to the baseline at both ends (addLines starts a new one each time).
                        var outline: [CGPoint] = [CGPoint(x: first.x, y: h)]
                        outline.append(contentsOf: line)
                        outline.append(CGPoint(x: last.x, y: h))
                        p.addLines(outline)
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [Theme.load.opacity(0.16), Theme.load.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                    Path { p in p.addLines(line) }
                        .stroke(Theme.load, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    Circle().fill(.white).frame(width: 8, height: 8).shadow(color: Theme.load.opacity(0.5), radius: 5)
                        .position(last)
                }
                if let now = chart.now {
                    Path { p in
                        p.move(to: CGPoint(x: now * w, y: 0))
                        p.addLine(to: CGPoint(x: now * w, y: h))
                    }
                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                ForEach(chart.labels.indices, id: \.self) { k in
                    let x = Double(k) / Double(max(chart.labels.count - 1, 1)) * w
                    Text(chart.labels[k]).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                        .position(x: min(max(x, 8), w - 8), y: h + 10)
                }
            }
        }
        .chartTextLimit()
        .scrubbing(count: chart.points.count, x: { i, w in chart.points[i].count == 2 ? chart.points[i][0] * w : nil },
                   tip: { i in i < chart.tips.count ? chart.tips[i] : nil })
        .chartAccessibility(title, chart.tips.last, points: chart.points.indices.compactMap { i in
            guard i < chart.tips.count, chart.points[i].count == 2, i % 4 == 0 else { return nil }
            return (chart.tips[i], chart.points[i][1])
        })
    }
}

/// Seven nights' sleep as bars, the typical night as a dashed line.
struct SleepBars: View {
    let bars: [Double?]
    let typical: Double?
    let labels: [String]
    var tips: [String?] = []
    var title = ""
    var summary: String? = nil

    static func x(_ i: Int, count n: Int, width w: CGFloat) -> CGFloat { w / Double(max(n, 1)) * (Double(i) + 0.5) }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            let slot = w / Double(max(bars.count, 1))
            ZStack(alignment: .topLeading) {
                ForEach(bars.indices, id: \.self) { i in
                    let v = bars[i] ?? 0
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i == bars.count - 1 ? Theme.sleep : Theme.sleep.opacity(0.45))
                        .frame(width: slot * 0.56, height: max(v * h, bars[i] == nil ? 0 : 2))
                        .position(x: slot * (Double(i) + 0.5), y: h - max(v * h, 2) / 2)
                    if i < labels.count {
                        Text(labels[i]).scaledFont(10).foregroundStyle(Theme.secondary)
                            .position(x: slot * (Double(i) + 0.5), y: h + 10)
                    }
                }
                if let t = typical {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h - t * h))
                        p.addLine(to: CGPoint(x: w, y: h - t * h))
                    }
                    .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
        .chartTextLimit()
        .scrubbing(count: bars.count, x: { i, w in Self.x(i, count: bars.count, width: w) },
                   tip: { i in i < tips.count ? tips[i] : nil })
        .chartAccessibility(title, summary, points: bars.indices.compactMap { i in
            guard let v = bars[i], i < tips.count, let t = tips[i] else { return nil }
            return (t, v)
        })
    }
}

// MARK: - Sleep

struct SleepDetailView: View {
    @EnvironmentObject var model: AppModel
    let d: Details.SleepDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard {
                Caption(text: d.durationLabel)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(d.duration ?? "–").scaledFont(52, .light).monospacedDigit().tracking(-1).foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    Text(d.unit).scaledFont(15).foregroundStyle(Theme.secondary)
                    Spacer()
                    Text(d.word).scaledFont(22, design: .serif).foregroundStyle(Theme.label)
                }
                .padding(.top, 2)
                Text(d.sentence).scaledFont(14).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                ScaleBar(value: d.scaleValue, band: d.scaleBand, labels: d.scaleLabels).padding(.top, 12)
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            if !d.stageRows.isEmpty {
                StagesCard(d: d)
            }
            DesignCard {
                HStack {
                    Caption(text: d.windowsTitle)
                    Spacer()
                    if d.windowsLegend.count == 2 {
                        HStack(spacing: 12) {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 3).fill(Theme.sleep.opacity(0.6)).frame(width: 6, height: 12)
                                Text(d.windowsLegend[0])
                            }
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.14)).frame(width: 12, height: 8)
                                Text(d.windowsLegend[1])
                            }
                        }
                        .scaledFont(11)
                        .foregroundStyle(Theme.secondary)
                        .accessibilityElement(children: .combine)
                    }
                }
                WindowsChart(windows: d.windows, bedtime: d.bedtime, dates: d.windowDates ?? [], tips: d.windowTips ?? [],
                             last: d.duration, title: d.windowsTitle, summary: d.windowsNote)
                    .frame(height: 196)
                    .padding(.top, 10)
                Note(text: d.windowsNote).padding(.top, 8)
            }
            if let title = d.dialTitle {
                DesignCard {
                    HStack {
                        Caption(text: title)
                        Spacer()
                        if let legend = d.dialLegend {
                            Text(legend).scaledFont(11).foregroundStyle(Theme.secondary)
                        }
                    }
                    RegularityDial(windows: d.windows, bedtime: d.bedtime, center: d.dialCenter, centerLabel: d.dialCenterLabel)
                        .frame(height: 256)
                        .padding(.top, 8)
                        .chartAccessibility(title, d.dialSummary)
                    if let facts = d.dialFacts, !facts.isEmpty {
                        FactsRow(facts: facts).padding(.top, 10)
                    }
                    if let note = d.dialNote { Note(text: note).padding(.top, 8) }
                }
            }
            NavigationLink(value: PlainDetail(kind: .vitals)) {
                DesignCard {
                    HStack {
                        Caption(text: d.vitalsTitle)
                        Spacer()
                        Image(systemName: "chevron.right").scaledFont(12, .bold).foregroundStyle(Theme.secondary)
                    }
                    Text(d.vitals).scaledFont(15).foregroundStyle(Theme.soft).padding(.top, 6)
                }
            }
            .buttonStyle(.plain)
            HowCard(title: d.howTitle, text: d.how)
        }
    }
}

/// Stages (design B_Sleep): the hypnogram, the shares of sleep as one bar, and each stage's time.
struct StagesCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let d: Details.SleepDetail

    var body: some View {
        DesignCard {
            HStack {
                Caption(text: d.stagesTitle)
                Spacer()
                Text(d.stagesTag).scaledFont(11).foregroundStyle(Theme.secondary)
            }
            if let blocks = d.blocks, !blocks.isEmpty, let lanes = d.lanes, lanes.count == 4 {
                Hypnogram(blocks: blocks, ticks: d.ticks ?? [], lanes: lanes, onset: d.onset, wake: d.wake, tips: d.stageTips ?? [])
                    .frame(height: 136)
                    .padding(.top, 10)
                    .chartAccessibility(d.stagesTitle, d.stagesSummary)
            } else {
                StagesBar(stages: d.stages).frame(height: 54).padding(.top, 10)
            }
            ShareBar(stages: d.stages)
                .frame(height: 10)
                .padding(.top, 14)
                .chartAccessibility(d.stagesTitle, d.sharesSummary)
            LazyVGrid(columns: flexibleColumns(4, spacing: 6, typeSize), alignment: .leading, spacing: 10) {
                ForEach(d.stageRows.indices, id: \.self) { i in
                    let row = d.stageRows[i]
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2).fill(Hypnogram.color(row.stage)).frame(width: 8, height: 8)
                            Text(row.name).scaledFont(11).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        Text(row.duration).scaledFont(19, .light).monospacedDigit().foregroundStyle(Theme.label)
                            .contentTransition(.numericText())
                        Text(row.share).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 10)
            Note(text: d.stagesNote).padding(.top, 10)
        }
    }
}

/// The night in four lanes (awake, REM, core, deep from the top), each stretch a block, thin links between them.
struct Hypnogram: View {
    let blocks: [Details.Block]
    let ticks: [Details.Tick]
    let lanes: [String]
    let onset: String?
    let wake: String?
    let tips: [String]

    static let left = 64.0, laneHeight = 22.0, gap = 8.0

    static func lane(_ s: RawData.Stage) -> Int {
        switch s {
        case .awake: return 0
        case .rem: return 1
        case .deep: return 3
        default: return 2
        }
    }

    /// One pale tone from deep (full) through core to REM (faintest); awake, which is not sleep, warm.
    static func color(_ s: RawData.Stage) -> Color {
        switch s {
        case .awake: return Theme.above.opacity(0.9)
        case .rem: return Theme.mark.opacity(0.30)
        case .deep: return Theme.mark
        default: return Theme.mark.opacity(0.58)
        }
    }

    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width - Self.left, 1)
            let mid = { (s: RawData.Stage) in Double(Self.lane(s)) * (Self.laneHeight + Self.gap) + Self.laneHeight / 2 }
            let bottom = 4 * (Self.laneHeight + Self.gap) + 6
            ZStack(alignment: .topLeading) {
                ForEach(0..<4, id: \.self) { k in
                    RoundedRectangle(cornerRadius: 6).fill(Theme.card2)
                        .frame(width: w, height: Self.laneHeight)
                        .offset(x: Self.left, y: Double(k) * (Self.laneHeight + Self.gap))
                    Text(lanes[k]).scaledFont(11).foregroundStyle(Theme.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: Self.left - 6, alignment: .leading)
                        .offset(y: Double(k) * (Self.laneHeight + Self.gap) + 4)
                }
                Path { p in
                    for i in blocks.indices.dropFirst() {
                        let a = blocks[i - 1], b = blocks[i]
                        guard Self.lane(a.stage) != Self.lane(b.stage) else { continue }
                        let x = Self.left + b.from * w
                        p.move(to: CGPoint(x: x, y: mid(a.stage)))
                        p.addLine(to: CGPoint(x: x, y: mid(b.stage)))
                    }
                }
                .stroke(Color.white.opacity(0.22), lineWidth: 1.5)
                ForEach(blocks.indices, id: \.self) { i in
                    let b = blocks[i]
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Self.color(b.stage))
                        .frame(width: max((b.to - b.from) * w, 1.5), height: Self.laneHeight - 6)
                        .shadow(color: b.stage == .deep ? Theme.mark.opacity(0.4) : .clear, radius: 5)
                        .offset(x: Self.left + b.from * w, y: Double(Self.lane(b.stage)) * (Self.laneHeight + Self.gap) + 3)
                }
                if let onset {
                    Text(onset).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                        .fixedSize().offset(x: Self.left, y: bottom)
                }
                ForEach(ticks.indices, id: \.self) { k in
                    Text(ticks[k].label).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                        .fixedSize()
                        .position(x: Self.left + ticks[k].at * w, y: bottom + 7)
                }
                if let wake {
                    Text(wake).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                        .fixedSize()
                        .frame(width: g.size.width, alignment: .trailing)
                        .offset(y: bottom)
                }
            }
        }
        .chartTextLimit()
        .scrubbing(count: blocks.count, x: { i, w in Self.left + (blocks[i].from + blocks[i].to) / 2 * max(w - Self.left, 1) },
                   tip: { i in i < tips.count ? tips[i] : nil })
    }
}

/// Deep, core and REM as shares of the time asleep, in one bar.
struct ShareBar: View {
    let stages: [Today.SleepTile.Stage]

    var body: some View {
        let order: [RawData.Stage] = [.deep, .core, .rem]
        let shares = order.map { s in stages.filter { Hypnogram.lane($0.stage) == Hypnogram.lane(s) }.reduce(0) { $0 + $1.share } }
        let total = max(shares.reduce(0, +), 0.0001)
        GeometryReader { g in
            let free = g.size.width - 2 * 2
            HStack(spacing: 2) {
                ForEach(order.indices, id: \.self) { k in
                    if shares[k] > 0 {
                        RoundedRectangle(cornerRadius: 4).fill(Hypnogram.color(order[k]))
                            .frame(width: max(free * shares[k] / total, 2))
                    }
                }
            }
        }
    }
}

/// The last 14 nights as floating bars from onset to wake on a clock that runs down the chart (design B_Sleep),
/// tonight's bedtime window as a band behind them.
struct WindowsChart: View {
    let windows: [Details.Window?]
    let bedtime: Details.Window?
    let dates: [String]
    let tips: [String?]
    let last: String?
    var title = ""
    var summary: String? = nil

    /// Whole hours (on the 18:00 clock) above the earliest onset and below the latest wake.
    var span: (top: Double, bottom: Double) {
        let froms = windows.compactMap { $0?.from } + (bedtime.map { [$0.from] } ?? [])
        let tos = windows.compactMap { $0?.to }
        let top = ((froms.min() ?? 5) - 0.25).rounded(.down)
        let bottom = ((tos.max() ?? 13) + 0.25).rounded(.up)
        return (top, max(bottom, top + 2))
    }

    static let left = 36.0

    static func x(_ i: Int, count n: Int, width w: CGFloat) -> CGFloat {
        let slot = (w - left) / Double(max(n, 1))
        return left + slot * (Double(i) + 0.5)
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 22
            let range = span
            let top = range.top, bottom = range.bottom
            let y = { (hour: Double) in (hour - top) / (bottom - top) * h }
            let n = windows.count
            let slot = (w - Self.left) / Double(max(n, 1))
            ZStack(alignment: .topLeading) {
                // A grid line every two hours, labelled on the left.
                ForEach(Array(stride(from: top.rounded(.up), through: bottom, by: 2)), id: \.self) { hour in
                    Path { p in
                        p.move(to: CGPoint(x: Self.left, y: y(hour)))
                        p.addLine(to: CGPoint(x: w, y: y(hour)))
                    }
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
                    Text(Self.clock(hour)).scaledFont(10).monospacedDigit().foregroundStyle(Theme.secondary)
                        .fixedSize()
                        .offset(y: y(hour) - 7)
                }
                if let b = bedtime {
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.07))
                        .frame(width: w - Self.left, height: max(y(b.to) - y(b.from), 2))
                        .offset(x: Self.left, y: y(b.from))
                }
                ForEach(windows.indices, id: \.self) { i in
                    if let win = windows[i] {
                        let isLast = i == n - 1
                        RoundedRectangle(cornerRadius: 4)
                            .fill(isLast ? Theme.sleep : Theme.sleep.opacity(0.55))
                            .frame(width: max(slot * 0.5, 3), height: max(y(win.to) - y(win.from), 3))
                            .shadow(color: isLast ? Theme.sleep.opacity(0.45) : .clear, radius: 6)
                            .offset(x: Self.x(i, count: n, width: w) - max(slot * 0.5, 3) / 2, y: y(win.from))
                        if isLast, let last {
                            Text(last).scaledFont(11, .semibold).monospacedDigit().foregroundStyle(Theme.label)
                                .fixedSize()
                                .frame(width: w, alignment: .trailing)
                                .offset(y: max(y(win.from) - 16, 0))
                        }
                    }
                }
                if dates.count == n, n > 2 {
                    ForEach([0, n / 2, n - 1], id: \.self) { i in
                        Text(dates[i]).scaledFont(10).foregroundStyle(Theme.secondary)
                            .fixedSize()
                            .position(x: min(max(Self.x(i, count: n, width: w), Self.left + 14), w - 18), y: h + 14)
                    }
                }
            }
        }
        .chartTextLimit()
        .scrubbing(count: windows.count, x: { i, w in Self.x(i, count: windows.count, width: w) },
                   tip: { i in i < tips.count ? tips[i] : nil })
        .chartAccessibility(title, summary, points: windows.indices.compactMap { i in
            guard let win = windows[i], i < tips.count, let t = tips[i] else { return nil }
            return (t, win.to - win.from)
        })
    }

    /// An hour on the 18:00 clock as "23:00".
    static func clock(_ hour: Double) -> String {
        let h = Int((hour + 18).truncatingRemainder(dividingBy: 24))
        return String(format: "%02d:00", h)
    }
}

/// A 24-hour dial (design B_Sleep): midnight at the top, each of the 14 nights an arc from onset to wake, the oldest
/// inside; newer nights brighter, last night glowing; tonight's bedtime window outermost.
struct RegularityDial: View {
    let windows: [Details.Window?]
    let bedtime: Details.Window?
    let center: String?
    let centerLabel: String?

    static let hours = ["00", "06", "12", "18"]

    /// Degrees for an hour on the 18:00 clock: midnight at the top, clockwise.
    static func angle(_ hour: Double) -> Double { -90 + (hour + 18) / 24 * 360 }

    /// The dial's centre, its outer ring (the bedtime window) and the rings of the nights, oldest at `inner`.
    struct Rings {
        let center: CGPoint
        let outer: CGFloat
        let inner: CGFloat
        let step: CGFloat
    }

    static func rings(_ size: CGSize, nights n: Int) -> Rings {
        let outer: CGFloat = min(size.width, size.height) / 2 - 18
        let inner: CGFloat = outer * 0.45
        let step: CGFloat = n > 1 ? (outer - 9 - inner) / CGFloat(n - 1) : 0
        return Rings(center: CGPoint(x: size.width / 2, y: size.height / 2), outer: outer, inner: inner, step: step)
    }

    static func point(_ c: CGPoint, _ r: CGFloat, radians a: Double) -> CGPoint {
        CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
    }

    /// A mark every hour, longer every six.
    static func ticks(_ c: CGPoint, _ outer: CGFloat) -> Path {
        var p = Path()
        for h in 0..<24 {
            let a: Double = (Double(h) * 15 - 90) * .pi / 180
            let long: CGFloat = h % 6 == 0 ? 9 : 6
            p.move(to: point(c, outer + 3, radians: a))
            p.addLine(to: point(c, outer + long, radians: a))
        }
        return p
    }

    /// Older nights fainter, last night full.
    static func opacity(_ i: Int, of n: Int) -> Double {
        i == n - 1 ? 1 : 0.25 + 0.55 * Double(i) / Double(max(n - 1, 1))
    }

    var body: some View {
        GeometryReader { g in
            let r = Self.rings(g.size, nights: windows.count)
            ZStack {
                Self.ticks(r.center, r.outer)
                    .stroke(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                ForEach(0..<4, id: \.self) { k in
                    Text(Self.hours[k]).scaledFont(10).foregroundStyle(Theme.secondary)
                        .position(Self.point(r.center, r.outer + 16, radians: (Double(k) * 90 - 90) * .pi / 180))
                }
                if let b = bedtime {
                    Self.arc(r.center, r.outer - 2, b).stroke(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                ForEach(windows.indices, id: \.self) { i in
                    if let win = windows[i] {
                        NightRing(path: Self.arc(r.center, r.inner + r.step * CGFloat(i), win),
                                  opacity: Self.opacity(i, of: windows.count), newest: i == windows.count - 1)
                    }
                }
                VStack(spacing: 2) {
                    if let center {
                        Text(center).scaledFont(19, .light).monospacedDigit().foregroundStyle(Theme.label)
                    }
                    if let centerLabel {
                        Text(centerLabel).scaledFont(11).foregroundStyle(Theme.secondary)
                    }
                }
                .position(r.center)
            }
        }
        .chartTextLimit()
    }

    /// One night's ring.
    struct NightRing: View {
        let path: Path
        let opacity: Double
        let newest: Bool

        var body: some View {
            path.stroke(Theme.sleep.opacity(opacity), style: StrokeStyle(lineWidth: newest ? 3.5 : 3, lineCap: .round))
                .shadow(color: newest ? Theme.sleep.opacity(0.45) : .clear, radius: 6)
        }
    }

    static func arc(_ c: CGPoint, _ r: CGFloat, _ w: Details.Window) -> Path {
        var p = Path()
        let start = angle(w.from), end = start + (w.to - w.from) / 24 * 360
        p.addArc(center: c, radius: r, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        return p
    }
}

// MARK: - Vitals

struct VitalsDetailView: View {
    let d: Details.VitalsDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard {
                Text(d.sentence).scaledFont(22, design: .serif).foregroundStyle(Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                Label(d.flag, systemImage: d.flagged ? "exclamationmark.triangle.fill" : "checkmark.circle")
                    .scaledFont(13)
                    .foregroundStyle(d.flagged ? Theme.above : Theme.secondary)
                    .padding(.top, 8)
                if let note = d.flagNote {
                    Text(note).scaledFont(13).foregroundStyle(Theme.soft).padding(.top, 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(d.drift, id: \.self) { line in
                    Label(line, systemImage: "arrow.up.right")
                        .scaledFont(13)
                        .foregroundStyle(Theme.above)
                        .padding(.top, 4)
                }
            }
            ForEach(d.rows.indices, id: \.self) { i in
                let row = d.rows[i]
                DesignCard {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(row.label).scaledFont(15, .semibold).foregroundStyle(Theme.label)
                        Spacer()
                        Text(row.value ?? "–").scaledFont(24, .light).monospacedDigit().foregroundStyle(Theme.label)
                            .contentTransition(.numericText())
                        if !row.unit.isEmpty {
                            Text(row.unit).scaledFont(11).foregroundStyle(Theme.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    BandSeries(series: row.series, title: row.label + " · " + d.subtitle).frame(height: 64).padding(.top, 8)
                    Text(row.note).scaledFont(12).monospacedDigit().foregroundStyle(Theme.secondary).padding(.top, 6)
                }
            }
            Note(text: d.note).padding(.horizontal, 4)
        }
    }
}

// MARK: - Load

struct LoadDetailView: View {
    let d: Details.LoadDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard {
                Caption(text: d.label)
                HStack(alignment: .firstTextBaseline) {
                    Text(d.value ?? "–").scaledFont(52, .light).monospacedDigit().tracking(-1).foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    Spacer()
                    Text(d.word).scaledFont(22, design: .serif).foregroundStyle(Theme.label)
                }
                if let advice = d.advice {
                    Text(advice).scaledFont(14).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                ScaleBar(value: d.scaleValue, band: d.scaleBand).padding(.top, 12)
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            DesignCard {
                Caption(text: d.todayTitle)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(d.todayValue ?? "–").scaledFont(32, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    if let range = d.todayRange {
                        Text(range).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                }
                .padding(.top, 4)
                if let b = d.buildUp {
                    // Design B_Load: how today's load built up, against today's range.
                    HStack {
                        Text(b.title).scaledFont(13).foregroundStyle(Theme.soft)
                        Spacer()
                        if b.legend.count == 2 {
                            Legend(items: [(Theme.load, b.legend[0]), (Theme.usual.opacity(0.4), b.legend[1])])
                        }
                    }
                    .padding(.top, 10)
                    BuildUpChart(chart: b, title: b.title).frame(height: 110).padding(.top, 8)
                } else {
                    ScaleBar(value: d.todayScale, band: d.todayBand).padding(.top, 8)
                }
                Note(text: d.todayNote).padding(.top, 8)
            }
            DesignCard {
                HStack {
                    Caption(text: d.weekTitle)
                    Spacer()
                    if d.weekLegend.count == 2 {
                        Legend(items: [(Theme.load, d.weekLegend[0]), (Theme.load.opacity(0.4), d.weekLegend[1])])
                    }
                }
                WeekBars(workouts: d.weekWorkouts, outside: d.weekOutside, labels: d.weekLabels, tips: d.weekTips ?? [],
                         title: d.weekTitle)
                    .frame(height: 120)
                    .padding(.top, 10)
            }
            DesignCard {
                HStack {
                    Caption(text: d.workoutsTitle)
                    Spacer()
                    Text(d.workoutsTag).scaledFont(11).foregroundStyle(Theme.secondary)
                }
                if d.workouts.isEmpty {
                    Note(text: d.noWorkouts).padding(.top, 8)
                }
                ForEach(d.workouts.indices, id: \.self) { i in
                    let w = d.workouts[i]
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.title).scaledFont(15, .semibold).foregroundStyle(Theme.label)
                                Text(w.meta).scaledFont(12).monospacedDigit().foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            if let load = w.load {
                                Text(load).scaledFont(20, .light).monospacedDigit().foregroundStyle(Theme.label)
                            }
                        }
                        if let zones = w.zones { ZonesBar(minutes: zones).frame(height: 6) }
                    }
                    .padding(.top, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            DesignCard {
                HStack {
                    Caption(text: d.weeksTitle)
                    Spacer()
                    Legend(items: [(Theme.usual.opacity(0.4), d.weeksLegend)])
                }
                BandSeries(series: d.weeks, title: d.weeksTitle).frame(height: 100).padding(.top, 10)
                Note(text: d.weeksNote).padding(.top, 8)
            }
            HowCard(title: d.howTitle, text: d.how)
        }
    }
}

/// Seven days of load: workouts at the bottom, the rest of the day above.
struct WeekBars: View {
    let workouts: [Double]
    let outside: [Double]
    let labels: [String]
    var tips: [String] = []
    var title = ""

    static func x(_ i: Int, count n: Int, width w: CGFloat) -> CGFloat { w / Double(max(n, 1)) * (Double(i) + 0.5) }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            let slot = w / Double(max(workouts.count, 1))
            ZStack(alignment: .topLeading) {
                ForEach(workouts.indices, id: \.self) { i in
                    let a = workouts[i] * h, b = (i < outside.count ? outside[i] : 0) * h
                    VStack(spacing: 2) {
                        if b > 0 { RoundedRectangle(cornerRadius: 3).fill(Theme.load.opacity(0.4)).frame(height: max(b, 2)) }
                        if a > 0 { RoundedRectangle(cornerRadius: 3).fill(Theme.load).frame(height: max(a, 2)) }
                    }
                    .frame(width: slot * 0.56, height: h, alignment: .bottom)
                    .position(x: slot * (Double(i) + 0.5), y: h / 2)
                    if i < labels.count {
                        Text(labels[i]).scaledFont(10).foregroundStyle(Theme.secondary)
                            .position(x: slot * (Double(i) + 0.5), y: h + 10)
                    }
                }
            }
        }
        .chartTextLimit()
        .scrubbing(count: workouts.count, x: { i, w in Self.x(i, count: workouts.count, width: w) },
                   tip: { i in i < tips.count ? tips[i] : nil })
        .chartAccessibility(title, nil, points: workouts.indices.compactMap { i in
            guard i < tips.count else { return nil }
            return (tips[i], workouts[i] + (i < outside.count ? outside[i] : 0))
        })
    }
}

/// Minutes in the watch's five heart-rate zones: the charts' pale tone from faint to full, one hue, so the order
/// reads without a legend.
struct ZonesBar: View {
    @EnvironmentObject var model: AppModel
    let minutes: [Double]
    static let colors = [0.20, 0.36, 0.54, 0.76, 1.0].map { Theme.mark.opacity($0) }

    var body: some View {
        GeometryReader { g in
            let total = max(minutes.reduce(0, +), 1)
            HStack(spacing: 2) {
                ForEach(minutes.indices, id: \.self) { i in
                    if minutes[i] > 0 {
                        RoundedRectangle(cornerRadius: 2).fill(Self.colors[min(i, 4)])
                            .frame(width: max(minutes[i] / total * (g.size.width - 8), 2))
                    }
                }
            }
        }
        .chartAccessibility(model.tr ? "Nabız bölgeleri" : "Heart-rate zones",
                            minutes.indices.filter { minutes[$0] > 0 }.map { i in
                                (model.tr ? "bölge \(i + 1): " : "zone \(i + 1): ") + Format.number(minutes[i], model.lang) + (model.tr ? " dk" : " min")
                            }.joined(separator: ", "))
    }
}

// MARK: - Daytime

struct DaytimeDetailView: View {
    let d: Details.DaytimeDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: nil) {
            DesignCard {
                Text(d.sentence).scaledFont(22, design: .serif).foregroundStyle(Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                FactsRow(facts: d.facts).padding(.top, 12)
                if let chart = d.chart {
                    DayChartView(chart: chart, title: d.title, readable: true).frame(height: 170).padding(.top, 12)
                }
                Note(text: d.chartNote).padding(.top, 8)
            }
            DesignCard {
                Caption(text: d.episodesTitle)
                if d.episodes.isEmpty {
                    Note(text: d.noEpisodes).padding(.top, 8)
                }
                ForEach(d.episodes.indices, id: \.self) { i in
                    let e = d.episodes[i]
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(e.time).scaledFont(15, .semibold).monospacedDigit().foregroundStyle(Theme.label)
                            Spacer()
                            Text(e.mean).scaledFont(13).monospacedDigit().foregroundStyle(Theme.above)
                        }
                        Text(e.note).scaledFont(13).foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 10)
                    .accessibilityElement(children: .combine)
                }
                if let note = d.workoutNote { Note(text: note).padding(.top, 10) }
            }
            DesignCard {
                Caption(text: d.monthTitle)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(d.monthValue ?? "–").scaledFont(32, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    if let detail = d.monthDetail {
                        Text(detail).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                }
                .padding(.top, 4)
                BandSeries(series: d.month, title: d.monthTitle).frame(height: 90).padding(.top, 8)
                Note(text: d.monthNote).padding(.top, 8)
            }
            Note(text: d.footer).padding(.horizontal, 4)
        }
    }
}
