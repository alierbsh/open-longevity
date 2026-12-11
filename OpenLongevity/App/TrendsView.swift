import Presentation
import SwiftUI

/// Trends: one metric over a period as the same scene as Today (the band is the usual range as it moved, the
/// trail the 7-day average, the lens a day), then what changed in the last four weeks and what is seen together
/// with each habit.
struct TrendsView: View {
    @EnvironmentObject var model: AppModel
    @State private var metric = 0
    @State private var period = 1

    var body: some View {
        let page = model.board?.trends
        let shown = page.flatMap { $0.metrics.isEmpty || $0.periods.isEmpty ? nil : $0 }
        Screen(page?.title ?? (model.tr ? "Eğilimler" : "Trends"), hero: shown.map(hero)) {
            if let page = shown {
                MetricChips(names: page.metrics.map(\.name), selected: $metric).padding(.top, 6)
                PeriodPicker(labels: page.periods.map(\.label), selected: $period)
                Text(page.chartNote)
                    .scaledFont(13).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                SectionTitle(title: page.changesTitle).padding(.bottom, -8)
                ChangesCard(page: page)
                SectionTitle(title: page.effectsTitle).padding(.bottom, -8)
                EffectsCard(page: page)
            } else if page == nil {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

extension TrendsView {
    /// The scene for the chosen metric and period: a little taller than Today's, for the big number.
    func hero(_ page: TrendsPage) -> (CGSize) -> AnyView {
        let m = page.metrics[min(metric, page.metrics.count - 1)]
        let days = page.periods[min(period, page.periods.count - 1)].days
        let lang = model.lang
        return { size in
            AnyView(TrendHero(page: page, metric: m, days: days, lang: lang, size: CGSize(width: size.width, height: size.height + 36)))
        }
    }
}

/// A metric over a period: the lens reads a day, and rests on the newest until it is moved.
struct TrendHero: View {
    @EnvironmentObject var model: AppModel
    let page: TrendsPage
    let metric: TrendsPage.Metric
    let days: Int
    let lang: Language
    let size: CGSize
    @State private var motion = SceneMotion()
    @State private var dragX: Double?
    /// Where the lens was left; nil: on the newest day.
    @State private var rest: Double?
    @State private var grab = 0.0

    var body: some View {
        let points = Array(metric.days.suffix(days))
        let geo = SceneGeometry.days(size: size, points: points, dotted: days <= 90)
        let i = geo.index(dragX ?? rest ?? geo.right)
        let newest = i >= points.count - 1
        let point = points.indices.contains(i) ? points[i] : nil
        let value = newest ? metric.summary(days: days, lang).value : point.flatMap { metric.reading($0, lang) }
        let when = newest ? (model.tr ? "bugün" : "today") : (page.date(daysAgo: points.count - 1 - i, lang) ?? "")
        HorizonScene(size: size, curve: geo.curve, dots: geo.dots, dotRadius: 2.1, restX: rest ?? geo.right, dragX: dragX,
                     motion: motion) { lens, radius in
            let lx = Double(lens.x), ly = Double(lens.y), width = Double(size.width)
            // The period's first day and its middle, under the trail.
            if points.count > 1 {
                Text(page.date(daysAgo: points.count - 1, lang) ?? "").font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(Theme.label.opacity(0.6)).fixedSize()
                    .offset(x: 20, y: geo.bottom + 14)
                    .allowsHitTesting(false)
                Text(page.date(daysAgo: (points.count - 1) / 2, lang) ?? "").font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(Theme.label.opacity(0.6)).fixedSize()
                    .position(x: geo.x(points.count / 2), y: geo.bottom + 21)
                    .allowsHitTesting(false)
            }
            // A touch on the trail brings the lens to that day.
            Color.clear.contentShape(Rectangle())
                .frame(width: size.width, height: max(geo.bottom - 40, 60))
                .position(x: size.width / 2, y: 70 + max(geo.bottom - 40, 60) / 2)
                .onTapGesture(coordinateSpace: .named("trend")) { p in rest = min(max(Double(p.x), 14), geo.right) }
                .accessibilityHidden(true)
            LensTag(text: when).position(x: min(max(lx, 64), width - 64), y: ly - radius - 26)
            Circle().fill(Color.white.opacity(0.001))
                .frame(width: 96, height: 96)
                .contentShape(Circle())
                .position(lens)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("trend"))
                    .onChanged { g in
                        if dragX == nil { grab = Double(g.startLocation.x) - lx }
                        dragX = min(max(Double(g.location.x) - grab, 14), geo.right)
                    }
                    .onEnded { _ in
                        rest = dragX
                        dragX = nil
                    })
                .accessibilityElement()
                .accessibilityLabel(metric.caption)
                .accessibilityValue(point.map { metric.tip($0, date: when, lang) } ?? when)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: rest = geo.x(min(i + 1, points.count - 1))
                    case .decrement: rest = geo.x(max(i - 1, 0))
                    @unknown default: break
                    }
                }
        }
        .overlay(alignment: .bottom) {
            HeroWords(kicker: metric.caption, headline: metric.headline(days: days, lang),
                      sentence: metric.kind == .recovery ? metric.spoken(days: days, lang) : metric.lede(days: days, lang),
                      headlineSize: 30) {
                if metric.kind != .recovery {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(value ?? "–").font(.system(size: 64, weight: .thin)).monospacedDigit().tracking(-2)
                            .foregroundStyle(Theme.label).contentTransition(.numericText())
                        if !metric.unit.isEmpty { Text(metric.unit).font(.system(size: 16)).foregroundStyle(Theme.secondary) }
                    }
                    .lineLimit(1)
                    .padding(.top, 2)
                }
            }
        }
        .coordinateSpace(.named("trend"))
        .clipped()
        .sensoryFeedback(.selection, trigger: i)
        // Another metric or period: the lens goes back to the newest day.
        .onChange(of: days) { _, _ in rest = nil }
        .onChange(of: metric.kind) { _, _ in rest = nil }
    }
}

struct MetricChips: View {
    let names: [String]
    @Binding var selected: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(names.indices, id: \.self) { i in
                    Button { withAnimation(.easeInOut(duration: 0.2)) { selected = i } } label: {
                        Text(names[i])
                            .scaledFont(13, .bold)
                            .foregroundStyle(i == selected ? Theme.label : Theme.secondary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(i == selected ? Color.white.opacity(0.16) : Color.white.opacity(0.06), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(i == selected ? 0.22 : 0.07), lineWidth: 1))
                    }
                }
            }
            .padding(.trailing, 16)
        }
        .padding(.trailing, -16)
    }
}

struct PeriodPicker: View {
    let labels: [String]
    @Binding var selected: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(labels.indices, id: \.self) { i in
                Button { withAnimation(.easeInOut(duration: 0.2)) { selected = i } } label: {
                    Text(labels[i])
                        .scaledFont(13, .bold)
                        .foregroundStyle(i == selected ? Theme.label : Theme.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                        .background(i == selected ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                }
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.07), in: Capsule())
    }
}

struct MetricChart: View {
    let page: TrendsPage
    let metric: TrendsPage.Metric
    let days: Int
    let lang: Language

    /// Day `i` of the period under the finger; nil on a day with nothing measured.
    func tip(_ points: [TrendsPage.Point], _ i: Int) -> String? {
        guard i < points.count, points[i].value != nil || points[i].mean != nil else { return nil }
        return metric.tip(points[i], date: page.date(daysAgo: points.count - 1 - i, lang) ?? "", lang)
    }

    var body: some View {
        let s = metric.summary(days: days, lang)
        let points = Array(metric.days.suffix(days))
        DesignCard(glow: Theme.accent, glowCenter: UnitPoint(x: 0.7, y: 0.2), glowStrength: 0.20, radius: 26,
                   padding: EdgeInsets(top: 16, leading: 12, bottom: 12, trailing: 12)) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Caption(text: metric.caption)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(s.value ?? "–").scaledFont(44, .heavy).monospacedDigit().tracking(-1)
                            .foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.5)
                        if !metric.unit.isEmpty {
                            Text(metric.unit).scaledFont(15, .bold).foregroundStyle(Theme.secondary)
                        }
                    }
                }
                Spacer(minLength: 8)
                if let change = s.change {
                    Text(change)
                        .scaledFont(12, .heavy).monospacedDigit()
                        .foregroundStyle(Theme.accentText)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.18), in: Capsule())
                        .overlay(Capsule().stroke(Theme.accent.opacity(0.4), lineWidth: 1))
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 4)
            SeriesChart(points: points, page: page, days: days, lang: lang)
                .frame(height: 200)
                .padding(.top, 10)
                // Touch and hold to read a day; VoiceOver reads the period and plays it as an audio graph.
                .scrubbing(count: points.count, x: { i, w in SeriesChart.x(i, count: points.count, width: w) },
                           tip: { i in tip(points, i) })
                .chartAccessibility(metric.caption, metric.spoken(days: days, lang),
                                    points: points.indices.compactMap { i in
                                        guard let v = points[i].value ?? points[i].mean, let t = tip(points, i) else { return nil }
                                        return (t, v)
                                    })
            Text(page.chartNote)
                .scaledFont(13).foregroundStyle(Theme.secondary)
                .padding(.top, 6).padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Nightly values as dots, the 7-day average as a bright line, the usual range as a band; two grid lines
/// and three dates.
struct SeriesChart: View {
    let points: [TrendsPage.Point]
    let page: TrendsPage
    let days: Int
    let lang: Language

    static let x0 = 24.0

    static func x(_ i: Int, count n: Int, width w: CGFloat) -> CGFloat {
        x0 + Double(i) * (w - x0) / Double(max(n - 1, 1))
    }

    var body: some View {
        GeometryReader { g in
            let x0 = Self.x0, w = g.size.width, plot = g.size.height - 18
            let values = points.flatMap { [$0.value, $0.mean, $0.low, $0.high].compactMap { $0 } }
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let pad = max((hi - lo) * 0.08, 0.5)
            let a = lo - pad, b = hi + pad
            let x = { (i: Int) in x0 + Double(i) * (w - x0) / Double(max(points.count - 1, 1)) }
            let y = { (v: Double) in 6 + (b - v) / (b - a) * (plot - 12) }
            let grid = Self.grid(a, b)
            ZStack(alignment: .topLeading) {
                Path { p in
                    for v in grid {
                        p.move(to: CGPoint(x: x0, y: y(v)))
                        p.addLine(to: CGPoint(x: w, y: y(v)))
                    }
                }
                .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                ForEach(grid, id: \.self) { v in
                    Text(Self.label(v)).scaledFont(10).foregroundStyle(Theme.secondary).position(x: 10, y: y(v))
                }
                ForEach(Self.runs(points.indices.map { points[$0].low != nil && points[$0].high != nil }), id: \.lowerBound) { run in
                    Path { p in
                        p.addLines(run.map { CGPoint(x: x($0), y: y(points[$0].high!)) } + run.reversed().map { CGPoint(x: x($0), y: y(points[$0].low!)) })
                        p.closeSubpath()
                    }
                    .fill(Theme.accent.opacity(0.18))
                }
                Path { p in
                    for i in points.indices {
                        guard let v = points[i].value else { continue }
                        let r = days > 120 ? 1.4 : 2.2
                        p.addEllipse(in: CGRect(x: x(i) - r, y: y(v) - r, width: 2 * r, height: 2 * r))
                    }
                }
                .fill(Theme.soft.opacity(0.55))
                ForEach(Self.runs(points.indices.map { points[$0].mean != nil }), id: \.lowerBound) { run in
                    Path { p in p.addLines(run.map { CGPoint(x: x($0), y: y(points[$0].mean!)) }) }
                        .stroke(Theme.accentLight, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .shadow(color: Theme.accent.opacity(0.9), radius: 6)
                }
                if let i = points.indices.last(where: { points[$0].mean != nil }), let m = points[i].mean {
                    Circle().fill(.white).frame(width: 11, height: 11).shadow(color: .white.opacity(0.8), radius: 6)
                        .position(x: x(i), y: y(m))
                }
                let n = points.count - 1
                Group {
                    Text(page.date(daysAgo: n, lang) ?? "").position(x: x0 + 14, y: plot + 10)
                    Text(page.date(daysAgo: n / 2, lang) ?? "").position(x: x(n / 2), y: plot + 10)
                    Text(page.date(daysAgo: 0, lang) ?? "").position(x: w - 14, y: plot + 10)
                }
                .scaledFont(10).foregroundStyle(Theme.secondary)
            }
        }
        .chartTextLimit()
    }

    /// Consecutive indices where `on` holds.
    static func runs(_ on: [Bool]) -> [ClosedRange<Int>] {
        var out: [ClosedRange<Int>] = [], start: Int?
        for (i, v) in on.enumerated() {
            if v, start == nil { start = i }
            if !v, let s = start { out.append(s...(i - 1)); start = nil }
        }
        if let s = start { out.append(s...(on.count - 1)) }
        return out
    }

    /// Two round grid values inside the scale.
    static func grid(_ a: Double, _ b: Double) -> [Double] {
        let span = b - a
        let raw = span / 3
        let mag = pow(10, floor(log10(max(raw, 1e-9))))
        let step = [1.0, 2, 2.5, 5, 10].map { $0 * mag }.first { $0 >= raw } ?? raw
        var v = (a / step).rounded(.up) * step
        var out: [Double] = []
        while v < b && out.count < 3 {
            out.append(v)
            v += step
        }
        return Array(out.prefix(2))
    }

    static func label(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v)
    }
}

struct ChangesCard: View {
    let page: TrendsPage

    var body: some View {
        DesignCard(padding: EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14)) {
            if page.changes.isEmpty {
                Text(page.noChange).scaledFont(14).foregroundStyle(Theme.soft).padding(.vertical, 12)
            }
            ForEach(page.changes.indices, id: \.self) { i in
                let c = page.changes[i]
                HStack(spacing: 12) {
                    Image(systemName: "arrow.up.right")
                        .scaledFont(14, .bold)
                        .foregroundStyle(c.favorable ? Theme.healthspan : Theme.attentionText)
                        .frame(width: 34, height: 34)
                        .background((c.favorable ? Theme.accent : Theme.attention).opacity(c.favorable ? 0.18 : 0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).scaledFont(15, .bold).foregroundStyle(Theme.label)
                        Text(c.detail).scaledFont(13).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                if i < page.changes.count - 1 { Divider().overlay(Theme.line) }
            }
        }
    }
}

struct EffectsCard: View {
    let page: TrendsPage

    var body: some View {
        DesignCard {
            HStack {
                Spacer().frame(width: 150)
                Text(page.worse)
                Spacer()
                Text(page.better)
            }
            .scaledFont(11, .bold).foregroundStyle(Theme.secondary)
            ForEach(page.effects.indices, id: \.self) { i in
                let e = page.effects[i]
                if i > 0 { Divider().overlay(Color.white.opacity(0.06)) }
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.title).scaledFont(13, .bold).foregroundStyle(e.clear ? Theme.label : Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(e.detail).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                    .frame(width: 142, alignment: .leading)
                    GeometryReader { g in
                        let w = g.size.width
                        let share = { (v: Double) in (v + 1) / 2 * w }
                        // The estimate and its interval are in the detail line beside it.
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 22).offset(x: w / 2)
                            Capsule().fill(e.clear ? Theme.accentLight : Theme.secondary.opacity(0.45))
                                .frame(width: max(share(e.high) - share(e.low), 2), height: 2)
                                .offset(x: share(e.low))
                            Circle().fill(e.clear ? Theme.accentLight : Color(hex: 0x6E7385))
                                .frame(width: 12, height: 12)
                                .shadow(color: e.clear ? Theme.accent.opacity(0.9) : .clear, radius: 5)
                                .offset(x: share(e.estimate) - 6)
                        }
                        .frame(height: 22)
                    }
                    .frame(height: 22)
                    .accessibilityHidden(true)
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
            Text(page.effectsNote)
                .scaledFont(13).foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
