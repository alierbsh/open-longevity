import Presentation
import SwiftUI

struct HealthspanView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject var model: AppModel
    /// Contributions left out of Body Age for a look at where it would stand without them, by name.
    @State private var off: Set<String> = []

    /// The scene: the years as arcs, a little taller than Today's.
    func hero(_ page: HealthspanPage) -> ((CGSize) -> AnyView)? {
        guard let rings = page.rings else { return nil }
        let off = off
        return { size in
            AnyView(RingsHero(page: page, rings: rings, off: off, size: CGSize(width: size.width, height: size.height + 40)))
        }
    }

    var body: some View {
        let page = model.board?.healthspan
        Screen(model.tr ? "Uzun vade" : "Healthspan", hero: page.flatMap(hero)) {
            if let page {
                // A board saved before the arcs: the card, until the next update.
                if page.rings == nil { Hero(page: page) }
                SectionTitle(title: page.contributionsTitle,
                             note: page.value == nil ? nil : (model.tr ? "Birine dokun, o sayılmasaydı nerede duracağını gör."
                                                                       : "Touch one to see where you would stand without it."))
                    .padding(.bottom, -8)
                ContributionsCard(page: page, off: $off)
                Text(page.status).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                if let direction = page.direction {
                    SectionTitle(title: page.directionTitle).padding(.bottom, -8)
                    DesignCard(padding: EdgeInsets(top: 14, leading: 12, bottom: 12, trailing: 12)) {
                        HStack(spacing: 8) {
                            let favorable = page.directionFavorable ?? true
                            let tint = favorable ? Theme.accent : Theme.attention
                            Text(direction)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(tint.opacity(0.18), in: Capsule())
                                .overlay(Capsule().stroke(tint.opacity(0.4), lineWidth: 1))
                                .foregroundStyle(favorable ? Theme.accentText : Theme.attentionText)
                            if let detail = page.directionDetail {
                                Text(detail).font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                            }
                        }
                        .padding(.horizontal, 2)
                        if let trend = page.trend, trend.count >= 2 {
                            let tips = page.trendTips ?? []
                            DirectionChart(points: trend, labels: page.trendLabels ?? []).frame(height: 150).padding(.top, 10)
                                .scrubbing(count: trend.count, x: { i, w in DirectionChart.x(trend, i, width: w) },
                                           tip: { i in i < tips.count ? tips[i] : nil })
                                .chartAccessibility(page.directionTitle, page.trendSummary,
                                                    points: trend.indices.compactMap { i in i < tips.count ? (tips[i], trend[i].favor) : nil })
                        }
                    }
                }
                if page.value != nil {
                    SectionTitle(title: page.changesTitle).padding(.bottom, -8)
                    if page.changes.isEmpty {
                        Card { Text(page.noChange ?? "").font(.footnote).foregroundStyle(Theme.soft) }
                    } else {
                        LazyVGrid(columns: flexibleColumns(2, spacing: 10, typeSize), spacing: 10) {
                            ForEach(page.changes, id: \.title) { ChangeCardView(card: $0) }
                        }
                    }
                    Text(page.footnote).font(.caption).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

private struct Hero: View {
    let page: HealthspanPage

    var body: some View {
        Card(glow: Theme.accent) {
            Caption(text: page.heading)
            if let value = page.value {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BigNumber(text: value, size: 60)
                    Text(page.label ?? "").font(.title3.weight(.semibold)).foregroundStyle(Theme.label)
                }
                if let range = page.range {
                    Text(range).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.soft)
                }
                if let difference = page.difference {
                    Text(difference).font(.subheadline.weight(.semibold))
                        .foregroundStyle(page.rings?.favorable == false ? Theme.attentionText : Theme.accentText)
                }
                if let rings = page.rings {
                    // The value and its range are written above; the arcs only draw them.
                    BodyAgeArcs(rings: rings).padding(.top, 2)
                    BodyAgeLegend(rings: rings)
                } else if let position = page.position {
                    // A board saved before the arcs: the strip, until the next update.
                    AxisStrip(position: position).frame(height: 32).padding(.top, 8).accessibilityHidden(true)
                    HStack {
                        Text(page.axisFavor)
                        Spacer()
                        Text("0")
                        Spacer()
                        Text(page.axisAgainst)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                }
                if let note = page.ageNote {
                    Text(note).font(.footnote).foregroundStyle(Theme.soft)
                }
            } else {
                Text(page.sentence).font(.body.weight(.semibold)).foregroundStyle(Theme.label)
                if let rings = page.rings {
                    // No number yet: the years alone, waiting for it.
                    BodyAgeArcs(rings: rings).padding(.top, 2)
                    BodyAgeLegend(rings: rings)
                }
            }
            Text(page.status).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Years in the person's favour run left, against them right; four years each side, zero in the middle.
private struct AxisStrip: View {
    let position: HealthspanPage.Position
    static let span = 4.0

    func x(_ favor: Double, _ width: CGFloat) -> CGFloat {
        CGFloat(0.5 - min(max(favor, -Self.span), Self.span) / Self.span / 2) * width
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, mid = g.size.height / 2
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.35), Theme.track, Theme.attention.opacity(0.3)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: w, height: 8)
                    .offset(y: mid - 4)
                let left = x(position.high, w), right = x(position.low, w)
                Capsule()
                    .fill(Theme.accentLight.opacity(0.7))
                    .frame(width: max(right - left, 6), height: 18)
                    .offset(x: left, y: mid - 9)
                Rectangle().fill(Color.white.opacity(0.5)).frame(width: 2, height: 28).offset(x: w / 2 - 1, y: mid - 14)
                Circle()
                    .fill(Color.white)
                    .frame(width: 22, height: 22)
                    .shadow(color: .white.opacity(0.7), radius: 8)
                    .offset(x: x(position.estimate, w) - 11, y: mid - 11)
            }
        }
    }
}

/// The contributions as one diverging chart: in the person's favour to the left of the zero line, against them to
/// the right, every row on the same axis, whose ends the header names.
private struct ContributionsCard: View {
    @EnvironmentObject var model: AppModel
    let page: HealthspanPage
    @Binding var off: Set<String>

    var body: some View {
        let span = page.contributionSpan ?? 1
        Card {
            if let favor = page.contributionAxisFavor, let against = page.contributionAxisAgainst {
                ContributionScale(favor: favor, against: against)
            }
            ForEach(Array(page.contributions.enumerated()), id: \.offset) { i, c in
                // A touch leaves the row out: the bright arc above moves to where Body Age would stand without it.
                Button {
                    if off.contains(c.name) { off.remove(c.name) } else { off.insert(c.name) }
                } label: {
                    ContributionRow(c: c, span: span).opacity(off.contains(c.name) ? 0.4 : 1).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(page.value == nil || c.years == nil || c.years == 0)
                .accessibilityAddTraits(off.contains(c.name) ? .isSelected : [])
                .accessibilityHint(model.tr ? "Bu sayılmadan Body Age’i gösterir" : "Shows Body Age without it")
                if i < page.contributions.count - 1 { Divider().overlay(Theme.line) }
            }
        }
        .sensoryFeedback(.selection, trigger: off)
    }
}

/// "1 yıl lehine · 0 · 1 yıl aleyhine" over the rows, the 0 over their zero line.
private struct ContributionScale: View {
    let favor: String
    let against: String

    var body: some View {
        ZStack {
            HStack {
                Text(favor)
                Spacer(minLength: 12)
                Text(against)
            }
            Text("0")
        }
        .font(.caption2.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(Theme.secondary)
        .padding(.bottom, 2)
        .accessibilityHidden(true)
    }
}

private struct ContributionRow: View {
    let c: HealthspanPage.Contribution
    let span: Double

    var color: Color {
        guard let y = c.years, y != 0 else { return Theme.secondary }
        return y > 0 ? Theme.accentText : Theme.attentionText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(c.name).font(.subheadline.weight(.semibold)).foregroundStyle(c.years == nil ? Theme.secondary : Theme.label)
                Spacer(minLength: 8)
                Text(c.text).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(color)
            }
            ContributionBar(years: c.years, span: span).accessibilityHidden(true)
            if let d = c.definition {
                Text(d).font(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}

/// One row's bar on the shared axis: a quiet track, the zero line through it, and the bar growing from that line,
/// flat there and rounded at its end. Zero is a dot on the line; a missing input, a dashed track.
private struct ContributionBar: View {
    let years: Double?
    let span: Double
    static let height: CGFloat = 10

    /// Length of the bar for a half width `half`; never shorter than its rounded end.
    func length(_ half: CGFloat) -> CGFloat {
        let share = min(abs(years ?? 0) / span, 1)
        return max(CGFloat(share) * half, Self.height / 2)
    }

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let mid: CGFloat = w / 2
            ZStack(alignment: .topLeading) {
                track(w)
                fill(mid)
                // The zero line, a little taller than the track: one dashed axis down the card.
                Capsule().fill(Theme.label.opacity(0.5)).frame(width: 2, height: Self.height + 8).offset(x: mid - 1, y: -4)
            }
        }
        .frame(height: Self.height)
        .padding(.vertical, 4)
    }

    @ViewBuilder func track(_ w: CGFloat) -> some View {
        if years == nil {
            Capsule().strokeBorder(Theme.track, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(width: w, height: Self.height)
        } else {
            Capsule().fill(Theme.track.opacity(0.6)).frame(width: w, height: Self.height)
        }
    }

    @ViewBuilder func fill(_ mid: CGFloat) -> some View {
        if let y = years, y != 0 {
            let l: CGFloat = length(mid)
            let r: CGFloat = Self.height / 2
            let corners = y > 0 ? RectangleCornerRadii(topLeading: r, bottomLeading: r)
                                : RectangleCornerRadii(bottomTrailing: r, topTrailing: r)
            UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
                .fill(y > 0 ? Theme.accentLight : Theme.attention)
                .frame(width: l, height: Self.height)
                .offset(x: y > 0 ? mid - l : mid)
        } else if years != nil {
            Circle().fill(Theme.secondary).frame(width: 8, height: 8).offset(x: mid - 4, y: (Self.height - 8) / 2)
        }
    }
}

private struct ChangeCardView: View {
    let card: HealthspanPage.ChangeCard

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BigNumber(text: card.value, size: 28, color: Theme.accentText)
            Text(card.label).font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
            Text(card.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.label).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            Text(card.detail).font(.caption).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.card)
                .overlay(RadialGradient(colors: [Theme.accent.opacity(0.18), .clear], center: .topLeading, startRadius: 0, endRadius: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

/// The estimate over six months, in years in favor (up), with its range as a ribbon and the zero line.
struct DirectionChart: View {
    let points: [HealthspanPage.TrendPoint]
    let labels: [String]

    static func x(_ points: [HealthspanPage.TrendPoint], _ i: Int, width w: CGFloat) -> CGFloat {
        guard let first = points.first, let last = points.last else { return 0 }
        let span = Double(first.daysAgo - last.daysAgo)
        return 24 + Double(first.daysAgo - points[i].daysAgo) / max(span, 1) * (w - 24)
    }

    var body: some View {
        GeometryReader { g in
            let x0 = 24.0, w = g.size.width, plot = g.size.height - 18
            let values: [Double] = points.flatMap { (p: HealthspanPage.TrendPoint) -> [Double] in [p.low, p.high] } + [0]
            let lo = (values.min() ?? -1) - 0.3, hi = (values.max() ?? 1) + 0.3
            // Oldest first: days ago fall from the first point to the last.
            let span = Double(points.first!.daysAgo - points.last!.daysAgo)
            let x = { (p: HealthspanPage.TrendPoint) in x0 + Double(points.first!.daysAgo - p.daysAgo) / max(span, 1) * (w - x0) }
            let y = { (v: Double) in 6 + (hi - v) / (hi - lo) * (plot - 12) }
            let mark = (hi - lo) > 3 ? 2.0 : 1.0
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.move(to: CGPoint(x: x0, y: y(0)))
                    p.addLine(to: CGPoint(x: w, y: y(0)))
                }
                .stroke(Color.white.opacity(0.25), lineWidth: 1)
                Path { p in
                    p.addLines(points.map { CGPoint(x: x($0), y: y($0.high)) } + points.reversed().map { CGPoint(x: x($0), y: y($0.low)) })
                    p.closeSubpath()
                }
                .fill(Theme.accent.opacity(0.22))
                Path { p in p.addLines(points.map { CGPoint(x: x($0), y: y($0.favor)) }) }
                    .stroke(Theme.accentLight, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .shadow(color: Theme.accent.opacity(0.9), radius: 6)
                if let last = points.last {
                    Circle().fill(.white).frame(width: 11, height: 11).shadow(color: .white.opacity(0.8), radius: 6)
                        .position(x: x(last), y: y(last.favor))
                }
                Text("0").position(x: 8, y: y(0))
                if mark < hi { Text(String(Int(mark))).position(x: 8, y: y(mark)) }
                if labels.count == 3 {
                    Text(labels[0]).position(x: x0 + 10, y: plot + 10)
                    Text(labels[1]).position(x: (x0 + w) / 2, y: plot + 10)
                    Text(labels[2]).position(x: w - 10, y: plot + 10)
                }
            }
            .scaledFont(10)
            .foregroundStyle(Theme.secondary)
        }
        .chartTextLimit()
    }
}
