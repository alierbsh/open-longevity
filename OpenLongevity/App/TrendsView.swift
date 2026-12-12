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
    @Environment(\.sceneTop) private var sceneTop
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
            // This page's title row is empty over most of the scene: the label may come up beside the settings button.
            LensLabel(text: when, lens: lens, radius: radius, width: width,
                      under: motion.turn(LensLabel.crowded(ly, top: sceneTop - 10)))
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
                            .scaledFont(13, .semibold)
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
                        .scaledFont(13, .semibold)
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
                        .scaledFont(14, .semibold)
                        .foregroundStyle(c.favorable ? Theme.healthspan : Theme.attentionText)
                        .frame(width: 34, height: 34)
                        .background((c.favorable ? Theme.accent : Theme.attention).opacity(c.favorable ? 0.18 : 0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).scaledFont(15, .semibold).foregroundStyle(Theme.label)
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
            .scaledFont(11, .semibold).foregroundStyle(Theme.secondary)
            ForEach(page.effects.indices, id: \.self) { i in
                let e = page.effects[i]
                if i > 0 { Divider().overlay(Color.white.opacity(0.06)) }
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.title).scaledFont(13, .semibold).foregroundStyle(e.clear ? Theme.label : Theme.secondary)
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
