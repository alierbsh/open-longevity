import Engine
import Presentation
import SwiftUI

/// Today (design B_Today): Recovery as the hero, the morning sentence, Sleep and Load side by side, the
/// daytime chart and the night vitals. The day pill opens earlier days; the calm view puts words before numbers.
struct TodayView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: AppModel

    var body: some View {
        let t = model.shownToday
        Screen(t?.title ?? (model.tr ? "Bugün" : "Today"), subtitle: t?.dateLine, days: true) {
            if let t {
                let d = model.shownDetails
                VStack(alignment: .leading, spacing: 12) {
                    ZoomLink(kind: .recovery) {
                        RecoveryHero(card: t.recovery, hero: t.hero, title: model.tr ? "Toparlanma" : "Recovery", calm: model.calm)
                    }
                    Text(t.sentence)
                        .scaledFont(17)
                        .foregroundStyle(Color(hex: 0xD9DCE5))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .fixedSize(horizontal: false, vertical: true)
                    let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12))
                                                             : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    tiles {
                        ZoomLink(kind: .sleep) { SleepTileView(tile: t.sleepTile, word: model.calm ? d?.sleep.word : nil) }
                        ZoomLink(kind: .load) { LoadTileView(tile: t.loadTile, word: model.calm ? d?.load.word : nil) }
                    }
                    ZoomLink(kind: .daytime) { DayCardView(card: t.day, calm: model.calm) }
                    ZoomLink(kind: .vitals) { NightCardView(card: t.night, calm: model.calm) }
                    ForEach(t.context, id: \.self) { line in
                        Text(line).font(.footnote).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
                    }
                }
                .buttonStyle(.plain)
                // A new day from the pill: numbers roll, the dot slides along the arc, bars grow.
                .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: t.date)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

/// A Today card that opens its page by growing into it.
struct ZoomLink<Label: View>: View {
    @Environment(\.zoomSpace) private var space
    let kind: DetailKind
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink(value: kind) {
            if let space {
                label().matchedTransitionSource(id: kind, in: space) {
                    $0.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
            } else {
                label()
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
    @Environment(\.dynamicTypeSize) private var typeSize
    let card: Today.RecoveryCard
    let hero: Today.Hero
    let title: String
    var calm = false

    var body: some View {
        DesignCard(glow: Theme.purple, glowCenter: UnitPoint(x: 0.5, y: 0.18), glowStrength: 0.30, radius: 26,
                   padding: EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16)) {
            HStack {
                Caption(text: title)
                Spacer()
                if let morning = hero.morning {
                    Text(morning).scaledFont(11, .semibold).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            HeroArc(position: card.position, word: card.word, evidence: card.evidence, below: hero.below, above: hero.above,
                    style: ArcStyle(card.state))
                .frame(width: 300, height: 176)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            if let n = card.progress {
                CalibrationDots(done: n, text: card.progressText).padding(.top, 8)
            }
            if let parts = card.parts {
                PartsList(parts: parts).padding(.top, 8)
            }
            LazyVGrid(columns: flexibleColumns(2, spacing: 8, typeSize), spacing: 8) {
                ForEach(card.chips, id: \.name) { ChipView(chip: $0, calm: calm) }
            }
            .padding(.top, 12)
            if let note = card.note {
                Text(note)
                    .scaledFont(13)
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// How the arc is drawn: the usual range solid, a provisional one dashed while it calibrates, nothing without data.
enum ArcStyle {
    case normal, calibrating, empty

    init(_ state: Recovery.Status) {
        switch state {
        case .calibrating: self = .calibrating
        case .noData: self = .empty
        default: self = .normal
        }
    }
}

/// The hero's semicircle: the ±2 band faint, the usual range bright, the night as a dot; the word inside. It draws
/// in from the left when it appears, and the dot slides along it to its place (still with Reduce Motion).
struct HeroArc: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let position: Double?
    let word: String
    let evidence: String
    let below: String
    let above: String
    var style: ArcStyle = .normal
    @State private var shown = false

    var body: some View {
        let c = CGPoint(x: 150, y: 150), r: CGFloat = 118
        let reveal = shown ? 360.0 : 180.0
        ZStack {
            ArcShape(from: 180, to: 360, radius: r, center: c, reveal: reveal)
                .stroke(Color(hex: style == .empty ? 0x1A1D27 : 0x252936), style: StrokeStyle(lineWidth: 16, lineCap: .round))
            switch style {
            case .normal:
                ArcShape(from: RecoveryArc.angle(-2), to: RecoveryArc.angle(2), radius: r, center: c, reveal: reveal)
                    .stroke(Theme.purple.opacity(0.30), style: StrokeStyle(lineWidth: 16))
                ArcShape(from: RecoveryArc.angle(-1), to: RecoveryArc.angle(1), radius: r, center: c, reveal: reveal)
                    .stroke(Theme.purple, style: StrokeStyle(lineWidth: 16))
                    .shadow(color: Theme.purple.opacity(0.7), radius: 8)
            case .calibrating:
                // A provisional range: dashed.
                ArcShape(from: RecoveryArc.angle(-1), to: RecoveryArc.angle(1), radius: r, center: c, reveal: reveal)
                    .stroke(Theme.purple.opacity(0.85), style: StrokeStyle(lineWidth: 16, dash: [7, 6]))
            case .empty:
                ArcShape(from: 180, to: 360, radius: r, center: c, reveal: reveal)
                    .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
            }
            if let p = position {
                let a = shown ? RecoveryArc.angle(p) : 180
                let provisional = style == .calibrating
                DotOnArc(angle: a, radius: r, center: c, size: provisional ? 11 : 13)
                    .fill(Theme.card)
                DotOnArc(angle: a, radius: r, center: c, size: provisional ? 8 : 9)
                    .fill(Color.white.opacity(provisional ? 0.85 : 1))
                    .shadow(color: .white.opacity(provisional ? 0.3 : 0.55), radius: 10)
            }
            Text(word)
                .scaledFont(style == .normal ? 34 : 23, .heavy)
                .tracking(-0.8)
                .foregroundStyle(Theme.label)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: 200)
                .position(x: 150, y: 110)
            Text(evidence)
                .scaledFont(13, .semibold)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 220)
                .position(x: 150, y: 143)
            Text(below).scaledFont(11, .semibold).foregroundStyle(Theme.secondary).position(x: 34, y: 167)
            Text(above).scaledFont(11, .semibold).foregroundStyle(Theme.secondary).position(x: 266, y: 167)
        }
        // The drawing keeps its size; its words grow only so far.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: shown)
        .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.25), value: position)
        .onAppear { shown = true }
        .accessibilityElement(children: .combine)
    }
}

/// The arc's geometry, shared by the onboarding and widgets: −3 on the left, +3 on the right.
struct RecoveryArc {
    static func angle(_ p: Double) -> Double { 180 + (min(max(p, -3), 3) + 3) / 6 * 180 }
}

/// Part of the arc, drawn up to `reveal` degrees (the draw-in animates it from 180 to 360).
struct ArcShape: Shape {
    let from: Double, to: Double, radius: CGFloat, center: CGPoint
    var reveal: Double = 360

    var animatableData: Double {
        get { reveal }
        set { reveal = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let end = min(to, reveal)
        guard end > from else { return p }
        p.addArc(center: center, radius: radius, startAngle: .degrees(from), endAngle: .degrees(end), clockwise: false)
        return p
    }
}

/// A dot on the arc at `angle` degrees: it moves along the arc, not across it, when the angle animates.
struct DotOnArc: Shape {
    var angle: Double
    let radius: CGFloat, center: CGPoint, size: CGFloat

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let a = angle * .pi / 180
        let x = center.x + radius * cos(a), y = center.y + radius * sin(a)
        return Path(ellipseIn: CGRect(x: x - size, y: y - size, width: 2 * size, height: 2 * size))
    }
}

/// Calibrating: one dot per night of the 14 the range needs (design B_States).
struct CalibrationDots: View {
    let done: Int
    let text: String?

    var body: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<14, id: \.self) { i in
                    Circle()
                        .fill(i < done ? Theme.purple : Color.clear)
                        .overlay(Circle().stroke(i < done ? Theme.purple : Color.white.opacity(0.18), lineWidth: 1.5))
                        .frame(width: 10, height: 10)
                }
            }
            .accessibilityHidden(true)
            Spacer()
            if let text {
                Text(text).scaledFont(12, .bold).monospacedDigit().foregroundStyle(Theme.label)
            }
        }
    }
}

/// No data: which parts still work without last night.
struct PartsList: View {
    let parts: [Today.RecoveryCard.Part]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 6) {
            ForEach(parts, id: \.text) { part in
                HStack(spacing: 5) {
                    Image(systemName: part.works ? "checkmark.circle.fill" : "circle.dashed")
                        .scaledFont(12, .semibold)
                        .foregroundStyle(part.works ? Theme.purpleLight : Theme.secondary)
                    Text(part.text).scaledFont(12).foregroundStyle(part.works ? Theme.soft : Theme.secondary)
                }
            }
        }
    }
}

struct ChipView: View {
    @EnvironmentObject var model: AppModel
    let chip: Today.Chip
    var calm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(text: chip.name)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if calm {
                    Text(chip.zone.map { Words.zone($0, model.lang).capitalizedFirst(model.lang) } ?? "–")
                        .scaledFont(17, .bold).foregroundStyle(Theme.label)
                } else {
                    Text(chip.value ?? "–").scaledFont(20, .bold).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    Text(chip.unit).scaledFont(12, .semibold).foregroundStyle(Theme.secondary)
                }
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
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // An input missing tonight: a dashed frame (design B_States), the reason in the note below.
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(chip.missing ? Color.white.opacity(0.22) : Theme.line,
                    style: StrokeStyle(lineWidth: 1, dash: chip.missing ? [4, 3] : [])))
        .accessibilityElement(children: .combine)
    }
}

extension String {
    /// "alışılmış" → "Alışılmış".
    func capitalizedFirst(_ lang: Language) -> String { prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + dropFirst() }
}

// MARK: - Sleep and Load

struct SleepTileView: View {
    let tile: Today.SleepTile
    /// The calm view's word in place of the duration.
    var word: String? = nil

    var body: some View {
        DesignCard(glow: Theme.sleep, glowStrength: 0.20) {
            Caption(text: tile.caption)
            if let word {
                Text(word).scaledFont(22, .heavy).foregroundStyle(Theme.label)
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6)
            } else {
                Text(tile.value ?? "–").scaledFont(38, .heavy).monospacedDigit().tracking(-1)
                    .foregroundStyle(Theme.label).padding(.top, 6)
                    .contentTransition(.numericText())
                Text(tile.detail ?? " ").scaledFont(12, .semibold).foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
            }
            StagesBar(stages: tile.stages).frame(height: 26).padding(.top, 12)
            HStack {
                Text(tile.onset ?? "")
                Spacer()
                Text(tile.wake ?? "")
            }
            .scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary)
            .padding(.top, 6)
        }
    }
}

/// Last night's stages as bars hanging from the top: the deeper the stage, the longer the bar.
struct StagesBar: View {
    @EnvironmentObject var model: AppModel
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
        .chartAccessibility(model.tr ? "Uyku evreleri" : "Sleep stages", summary)
    }

    /// "Derin %18, çekirdek %57, REM %25, uyanık %2".
    var summary: String {
        let names: [(RawData.Stage, String, String)] = [(.deep, "derin", "deep"), (.core, "çekirdek", "core"), (.rem, "REM", "REM"),
                                                        (.awake, "uyanık", "awake")]
        return names.compactMap { stage, tr, en in
            let share = stages.filter { $0.stage == stage }.reduce(0) { $0 + $1.share }
            guard share > 0 else { return nil }
            return (model.tr ? tr : en) + " " + Format.percent(share * 100, model.lang)
        }.joined(separator: ", ")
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
    @EnvironmentObject var model: AppModel
    let tile: Today.LoadTile
    /// The calm view's word in place of the week's load.
    var word: String? = nil

    var body: some View {
        DesignCard(glow: Theme.load, glowStrength: 0.22) {
            Caption(text: tile.caption)
            if let word {
                Text(word).scaledFont(22, .heavy).foregroundStyle(Theme.label)
                    .lineLimit(2).minimumScaleFactor(0.6).padding(.top, 6)
            } else {
                Text(tile.value ?? "–").scaledFont(38, .heavy).monospacedDigit().tracking(-1)
                    .foregroundStyle(Theme.label).padding(.top, 6)
                    .contentTransition(.numericText())
                Text(tile.detail ?? " ").scaledFont(12, .semibold).monospacedDigit().foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
            }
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
            .chartAccessibility(model.tr ? "Son 7 günün yükü" : "Load of the last 7 days",
                                model.tr ? "Her gün için bir çubuk; sağdaki bugün." : "One bar for each day; today on the right.")
            HStack {
                Text(tile.first)
                Spacer()
                Text(tile.last)
            }
            .scaledFont(11).foregroundStyle(Theme.secondary)
            .padding(.top, 6)
        }
    }
}

// MARK: - Daytime

struct DayCardView: View {
    let card: Today.DayCard
    var calm = false

    var body: some View {
        DesignCard(padding: EdgeInsets(top: 14, leading: 14, bottom: 12, trailing: 14)) {
            HStack(alignment: .firstTextBaseline) {
                Caption(text: card.caption)
                Spacer()
                if !calm {
                    Text(card.value).scaledFont(12, .semibold).monospacedDigit().foregroundStyle(Theme.secondary)
                        .contentTransition(.numericText())
                }
            }
            if let chart = card.chart {
                DayChartView(chart: chart, title: card.caption).frame(height: 120).padding(.top, 10)
            }
            Text(card.note)
                .scaledFont(13)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DayChartView: View {
    @EnvironmentObject var model: AppModel
    let chart: Today.DayChart
    var title = ""
    /// On the Daytime page: touch and hold to read the hour.
    var readable = false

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
                    Text(chart.workoutLabel).scaledFont(10, .semibold).foregroundStyle(Theme.secondary)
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
                Text(chart.fromLabel).scaledFont(10).foregroundStyle(Theme.secondary).position(x: 7, y: plot + 8)
                Text(chart.toLabel).scaledFont(10).foregroundStyle(Theme.secondary).position(x: w - 7, y: plot + 8)
            }
        }
        .chartTextLimit()
        .modifier(DayChartReading(chart: chart, on: readable))
        .chartAccessibility(title, summary, points: points.map { ($0.tip, $0.value) })
    }

    /// Every reading of the day, in order.
    var points: [(hour: Double, value: Double, tip: String)] {
        chart.line.flatMap { $0 }.map { p in
            (p.hour, p.value, Self.clock(p.hour) + " · " + Format.number(p.value, model.lang) + " " + Words.bpm(model.lang))
        }
    }

    var summary: String {
        let values = points.map(\.value)
        guard let lo = values.min(), let hi = values.max() else { return model.tr ? "Henüz ölçüm yok." : "No readings yet." }
        let unit = " " + Words.bpm(model.lang)
        let above = chart.above.map { Self.clock($0.from) + "–" + Self.clock($0.to) }
        var out = model.tr ? "Dururken nabız \(Format.number(lo, model.lang)) ile \(Format.number(hi, model.lang))\(unit) arası."
                           : "Heart rate at rest between \(Format.number(lo, model.lang)) and \(Format.number(hi, model.lang))\(unit)."
        if !above.isEmpty {
            out += model.tr ? " Alışılmışın üstünde: \(above.joined(separator: ", "))." : " Above usual: \(above.joined(separator: ", "))."
        }
        return out
    }

    static func clock(_ hour: Double) -> String {
        let m = Int((hour * 60).rounded())
        return String(format: "%02d:%02d", (m / 60) % 24, m % 60)
    }
}

/// Touch and hold on the Daytime page's chart (not on Today's card, which opens the page).
private struct DayChartReading: ViewModifier {
    @EnvironmentObject var model: AppModel
    let chart: Today.DayChart
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            let points = chart.line.flatMap { $0 }
            content.scrubbing(count: points.count, x: { i, w in
                (points[i].hour - chart.fromHour) / (chart.toHour - chart.fromHour) * w
            }, tip: { i in
                DayChartView.clock(points[i].hour) + " · " + Format.number(points[i].value, model.lang) + " " + Words.bpm(model.lang)
            })
        } else {
            content
        }
    }
}

// MARK: - Night vitals

struct NightCardView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let card: Today.NightCard
    var calm = false

    var body: some View {
        DesignCard {
            HStack(alignment: .firstTextBaseline) {
                Caption(text: card.caption)
                Spacer()
                Text(card.summary)
                    .scaledFont(12, .bold)
                    .foregroundStyle(card.attention ? Theme.attentionText : Theme.healthspan)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            LazyVGrid(columns: flexibleColumns(3, spacing: 8, typeSize), spacing: 8) {
                ForEach(card.tiles, id: \.label) { VitalTileView(tile: $0, calm: calm) }
            }
            .padding(.top, 10)
            Text(card.note)
                .scaledFont(13)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct VitalTileView: View {
    @EnvironmentObject var model: AppModel
    let tile: Today.VitalTile
    var calm = false

    /// Tonight inside its band (the calm view's word).
    var usual: Bool? {
        guard let v = tile.points.last ?? nil, let lo = tile.bandLow, let hi = tile.bandHigh else { return nil }
        return lo <= v && v <= hi
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tile.label).scaledFont(11, .semibold).foregroundStyle(Theme.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if calm {
                    Text(usual.map { $0 ? (model.tr ? "Alışılmış" : "Usual") : (model.tr ? "Dışarıda" : "Outside") } ?? "–")
                        .scaledFont(14, .bold).foregroundStyle(usual == false ? Theme.attentionText : Theme.label)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(tile.value ?? "–").scaledFont(16, .bold).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    if !tile.unit.isEmpty {
                        Text(tile.unit).scaledFont(10, .semibold).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                }
            }
            .padding(.top, 2)
            Sparkline(points: tile.points, bandLow: tile.bandLow, bandHigh: tile.bandHigh)
                .frame(height: 30)
                .padding(.top, 4)
                .chartAccessibility(model.tr ? "Son 14 gece" : "Last 14 nights",
                                    usual.map { $0 ? (model.tr ? "Bu gece kişisel aralığın içinde" : "Tonight inside your range")
                                                   : (model.tr ? "Bu gece kişisel aralığın dışında" : "Tonight outside your range") })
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
    }
}
