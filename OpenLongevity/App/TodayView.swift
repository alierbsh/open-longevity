import Engine
import Presentation
import SwiftUI

/// Today (design B_Today): Recovery as the hero, the morning sentence, Sleep and Load side by side, the
/// daytime chart and the night vitals.
struct TodayView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let t = model.board?.today
        Screen(t?.title ?? (model.tr ? "Bugün" : "Today"), subtitle: t?.dateLine) {
            if let t {
                VStack(alignment: .leading, spacing: 12) {
                    NavigationLink(value: DetailKind.recovery) {
                        RecoveryHero(card: t.recovery, hero: t.hero, title: model.tr ? "Toparlanma" : "Recovery")
                    }
                    Text(t.sentence)
                        .font(.system(size: 17))
                        .foregroundStyle(Color(hex: 0xD9DCE5))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 12) {
                        NavigationLink(value: DetailKind.sleep) { SleepTileView(tile: t.sleepTile) }
                        NavigationLink(value: DetailKind.load) { LoadTileView(tile: t.loadTile) }
                    }
                    NavigationLink(value: DetailKind.daytime) { DayCardView(card: t.day) }
                    NavigationLink(value: DetailKind.vitals) { NightCardView(card: t.night) }
                    ForEach(t.context, id: \.self) { line in
                        Text(line).font(.footnote).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
                    }
                }
                .buttonStyle(.plain)
                .navigationDestination(for: DetailKind.self) { DetailView(kind: $0) }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

/// A design card: rounded, a hairline border, a soft glow from one corner.
struct DesignCard<Content: View>: View {
    var glow: Color?
    var glowCenter: UnitPoint = .topLeading
    var glowStrength = 0.22
    var radius: CGFloat = 24
    var padding: EdgeInsets = EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.card)
                    .overlay {
                        if let glow {
                            RadialGradient(colors: [glow.opacity(glowStrength), glow.opacity(0)], center: glowCenter,
                                           startRadius: 0, endRadius: 240)
                                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                        }
                    }
            }
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

// MARK: - Recovery

struct RecoveryHero: View {
    let card: Today.RecoveryCard
    let hero: Today.Hero
    let title: String

    var body: some View {
        DesignCard(glow: Theme.purple, glowCenter: UnitPoint(x: 0.5, y: 0.18), glowStrength: 0.30, radius: 26,
                   padding: EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16)) {
            HStack {
                Caption(text: title)
                Spacer()
                if let morning = hero.morning {
                    Text(morning).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            HeroArc(position: card.position, word: card.word, evidence: card.evidence, below: hero.below, above: hero.above)
                .frame(width: 300, height: 176)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(card.chips, id: \.name) { ChipView(chip: $0) }
            }
            .padding(.top, 12)
            if let note = card.note {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The hero's semicircle: the ±2 band faint, the usual range bright, the night as a dot; the word inside.
struct HeroArc: View {
    let position: Double?
    let word: String
    let evidence: String
    let below: String
    let above: String

    var body: some View {
        ZStack {
            let c = CGPoint(x: 150, y: 150), r: CGFloat = 118
            ArcShape(from: 180, to: 360, radius: r, center: c)
                .stroke(Color(hex: 0x252936), style: StrokeStyle(lineWidth: 16, lineCap: .round))
            ArcShape(from: RecoveryArc.angle(-2), to: RecoveryArc.angle(2), radius: r, center: c)
                .stroke(Theme.purple.opacity(0.30), style: StrokeStyle(lineWidth: 16))
            ArcShape(from: RecoveryArc.angle(-1), to: RecoveryArc.angle(1), radius: r, center: c)
                .stroke(Theme.purple, style: StrokeStyle(lineWidth: 16))
                .shadow(color: Theme.purple.opacity(0.7), radius: 8)
            if let p = position {
                let a = RecoveryArc.angle(p) * .pi / 180
                Circle().fill(.white)
                    .overlay(Circle().stroke(Theme.card, lineWidth: 4))
                    .frame(width: 22, height: 22)
                    .shadow(color: .white.opacity(0.55), radius: 10)
                    .position(x: c.x + r * cos(a), y: c.y + r * sin(a))
            }
            Text(word)
                .font(.system(size: 34, weight: .heavy))
                .tracking(-0.8)
                .foregroundStyle(Theme.label)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: 200)
                .position(x: 150, y: 110)
            Text(evidence)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 220)
                .position(x: 150, y: 143)
            Text(below).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary).position(x: 34, y: 167)
            Text(above).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary).position(x: 266, y: 167)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The arc's geometry, shared by the onboarding and widgets: −3 on the left, +3 on the right.
struct RecoveryArc {
    static func angle(_ p: Double) -> Double { 180 + (min(max(p, -3), 3) + 3) / 6 * 180 }
}

struct ArcShape: Shape {
    let from: Double, to: Double, radius: CGFloat, center: CGPoint

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addArc(center: center, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return p
    }
}

struct ChipView: View {
    let chip: Today.Chip

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(text: chip.name)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(chip.value ?? "–").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                Text(chip.unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.secondary)
            }
            .padding(.top, 4)
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track).frame(height: 4)
                    if chip.banded {
                        Capsule().fill(Theme.purple).frame(width: w / 3, height: 4).offset(x: w / 3)
                    }
                    if let dot = chip.dot {
                        Circle().fill(.white)
                            .overlay(Circle().stroke(Theme.card2, lineWidth: 2))
                            .frame(width: 10, height: 10)
                            .offset(x: dot * w - 5)
                    }
                }
                .frame(height: 10)
            }
            .frame(height: 10)
            .padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

// MARK: - Sleep and Load

struct SleepTileView: View {
    let tile: Today.SleepTile

    var body: some View {
        DesignCard(glow: Theme.sleep, glowStrength: 0.20) {
            Caption(text: tile.caption)
            Text(tile.value ?? "–").font(.system(size: 38, weight: .heavy)).monospacedDigit().tracking(-1)
                .foregroundStyle(Theme.label).padding(.top, 6)
            Text(tile.detail ?? " ").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
            StagesBar(stages: tile.stages).frame(height: 26).padding(.top, 12)
            HStack {
                Text(tile.onset ?? "")
                Spacer()
                Text(tile.wake ?? "")
            }
            .font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary)
            .padding(.top, 6)
        }
    }
}

/// Last night's stages as bars hanging from the top: the deeper the stage, the longer the bar.
struct StagesBar: View {
    let stages: [Today.SleepTile.Stage]

    var body: some View {
        GeometryReader { g in
            let gap = 2.0, free = max(g.size.width - gap * Double(max(stages.count - 1, 0)), 0)
            HStack(alignment: .top, spacing: gap) {
                ForEach(stages.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Self.color(stages[i].stage))
                        .frame(width: max(free * stages[i].share, 1), height: g.size.height * stages[i].depth)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityHidden(true)
    }

    static func color(_ s: RawData.Stage) -> Color {
        switch s {
        case .deep: return Theme.sleep
        case .rem: return Color(hex: 0x7FD0DC)
        case .awake: return Color(hex: 0x5B6070)
        default: return Theme.sleep.opacity(0.6)
        }
    }
}

struct LoadTileView: View {
    let tile: Today.LoadTile

    var body: some View {
        DesignCard(glow: Theme.load, glowStrength: 0.22) {
            Caption(text: tile.caption)
            Text(tile.value ?? "–").font(.system(size: 38, weight: .heavy)).monospacedDigit().tracking(-1)
                .foregroundStyle(Theme.label).padding(.top, 6)
            Text(tile.detail ?? " ").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(tile.bars.indices, id: \.self) { i in
                        UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
                            .fill(i == tile.bars.count - 1 ? Theme.load.opacity(0.45) : Theme.load)
                            .frame(height: g.size.height * (tile.bars[i] ?? 0.04))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 44)
            .padding(.top, 8)
            HStack {
                Text(tile.first)
                Spacer()
                Text(tile.last)
            }
            .font(.system(size: 11)).foregroundStyle(Theme.secondary)
            .padding(.top, 6)
        }
    }
}

// MARK: - Daytime

struct DayCardView: View {
    let card: Today.DayCard

    var body: some View {
        DesignCard(padding: EdgeInsets(top: 14, leading: 14, bottom: 12, trailing: 14)) {
            HStack(alignment: .firstTextBaseline) {
                Caption(text: card.caption)
                Spacer()
                Text(card.value).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            if let chart = card.chart {
                DayChartView(chart: chart).frame(height: 120).padding(.top, 10)
            }
            Text(card.note)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DayChartView: View {
    let chart: Today.DayChart

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, plot = g.size.height - 16
            let x = { (h: Double) in (h - chart.fromHour) / (chart.toHour - chart.fromHour) * w }
            let y = { (v: Double) in 4 + (chart.high - v) / (chart.high - chart.low) * (plot - 8) }
            ZStack(alignment: .topLeading) {
                Path { p in
                    for v in chart.grid {
                        p.move(to: CGPoint(x: 0, y: y(v)))
                        p.addLine(to: CGPoint(x: w, y: y(v)))
                    }
                }
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                ForEach(chart.band.indices, id: \.self) { i in
                    let run = chart.band[i]
                    Path { p in
                        p.addLines(run.map { CGPoint(x: x($0.hour), y: y($0.high)) } + run.reversed().map { CGPoint(x: x($0.hour), y: y($0.low)) })
                        p.closeSubpath()
                    }
                    .fill(Theme.purple.opacity(0.20))
                }
                ForEach(chart.workouts.indices, id: \.self) { i in
                    let s = chart.workouts[i]
                    RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06))
                        .frame(width: max(x(s.to) - x(s.from), 2), height: plot)
                        .offset(x: x(s.from))
                    Text(chart.workoutLabel).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
                        .fixedSize()
                        .position(x: (x(s.from) + x(s.to)) / 2, y: plot + 8)
                }
                ForEach(chart.above.indices, id: \.self) { i in
                    let s = chart.above[i]
                    RoundedRectangle(cornerRadius: 6).fill(Theme.attention.opacity(0.16))
                        .frame(width: max(x(s.to) - x(s.from), 2), height: plot)
                        .offset(x: x(s.from))
                }
                ForEach(chart.line.indices, id: \.self) { i in
                    let run = chart.line[i]
                    Path { p in p.addLines(run.map { CGPoint(x: x($0.hour), y: y($0.value)) }) }
                        .stroke(Theme.label, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    ForEach(run.indices, id: \.self) { k in
                        if chart.above.contains(where: { $0.from <= run[k].hour && run[k].hour <= $0.to }) {
                            Circle().fill(Theme.attention).frame(width: 7, height: 7)
                                .shadow(color: Theme.attention.opacity(0.8), radius: 4)
                                .position(x: x(run[k].hour), y: y(run[k].value))
                        }
                    }
                }
                if let now = chart.now {
                    Path { p in
                        p.move(to: CGPoint(x: x(now), y: 0))
                        p.addLine(to: CGPoint(x: x(now), y: plot))
                    }
                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                if let last = chart.line.last?.last {
                    Circle().fill(.white).frame(width: 9, height: 9).shadow(color: .white.opacity(0.7), radius: 5)
                        .position(x: x(last.hour), y: y(last.value))
                }
                Text(chart.fromLabel).font(.system(size: 10)).foregroundStyle(Theme.secondary).position(x: 7, y: plot + 8)
                Text(chart.toLabel).font(.system(size: 10)).foregroundStyle(Theme.secondary).position(x: w - 7, y: plot + 8)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Night vitals

struct NightCardView: View {
    let card: Today.NightCard

    var body: some View {
        DesignCard {
            HStack(alignment: .firstTextBaseline) {
                Caption(text: card.caption)
                Spacer()
                Text(card.summary)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(card.attention ? Theme.attentionText : Theme.healthspan)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(card.tiles, id: \.label) { VitalTileView(tile: $0) }
            }
            .padding(.top, 10)
            Text(card.note)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct VitalTileView: View {
    let tile: Today.VitalTile

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tile.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(tile.value ?? "–").font(.system(size: 16, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                if !tile.unit.isEmpty {
                    Text(tile.unit).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            .padding(.top, 2)
            Sparkline(points: tile.points, bandLow: tile.bandLow, bandHigh: tile.bandHigh)
                .frame(height: 30)
                .padding(.top, 4)
        }
        .padding(.horizontal, 9)
        .padding(.top, 9)
        .padding(.bottom, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

/// Fourteen nights as a line over the personal range's band; tonight as a dot.
struct Sparkline: View {
    let points: [Double?]
    let bandLow: Double?
    let bandHigh: Double?

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let x = { (i: Int) in 3 + Double(i) * (w - 6) / Double(max(points.count - 1, 1)) }
            let y = { (v: Double) in 3 + (1 - v) * (h - 6) }
            ZStack(alignment: .topLeading) {
                if let lo = bandLow, let hi = bandHigh {
                    RoundedRectangle(cornerRadius: 3).fill(Theme.purple.opacity(0.22))
                        .frame(width: w, height: max(y(lo) - y(hi), 2))
                        .offset(y: y(hi))
                }
                Path { p in
                    var started = false
                    for (i, v) in points.enumerated() {
                        guard let v else { started = false; continue }
                        let pt = CGPoint(x: x(i), y: y(v))
                        if started { p.addLine(to: pt) } else { p.move(to: pt); started = true }
                    }
                }
                .stroke(Theme.soft, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                if let i = points.indices.last, let v = points[i] {
                    Circle().fill(.white).frame(width: 6, height: 6).position(x: x(i), y: y(v))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
