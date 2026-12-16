import Engine
import Presentation
import SwiftUI

/// Today: the band of light is the usual range, the lens the chosen night. Under it that night's measures, each on
/// its own line against its own range, then the day and the night's vitals. Dragging the lens back opens earlier
/// nights; the rows follow it at once, the cards and the pages behind them a moment later.
struct TodayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: AppModel
    /// The night under the lens, in days before the newest (0: last night).
    @State private var ago = 0

    /// The block under the hero: last night's, when it sat outside its range.
    var shownMeaning: Trail.Meaning? {
        #if DEBUG
        // The Screenshots workflow (`-OLScreen meaning`): the block as it reads after three nights under the range.
        if ScreenshotMode.screen == "meaning" {
            return Trail.meaning(level: -1, window: [Int](repeating: 0, count: 23) + [-1, 0, -1, -1, -1], streak: 3, model.lang)
        }
        #endif
        return ago == 0 && model.shownDay == nil ? model.board?.trail?.meaning : nil
    }

    var body: some View {
        let t = model.shownToday
        let trail = model.board?.trail
        let nights = trail?.nights ?? []
        let index = nights.count - 1 - ago
        let night = nights.indices.contains(index) ? nights[index] : nil
        Screen(night?.date ?? t?.date ?? (model.tr ? "Bugün" : "Today"), subtitle: ago == 0 ? t?.updated : nil, days: true,
               hero: { size in AnyView(TodayHero(trail: trail, today: t, ago: $ago, size: size)) },
               accessory: ago > 0 ? AnyView(BackToToday(label: trail?.back ?? (model.tr ? "Bugün" : "Today")) {
                   ago = 0
                   model.showDay(nil)
               }) : nil) {
            if let t {
                VStack(alignment: .leading, spacing: 0) {
                    RecoveryNotes(card: t.recovery)
                    // What a night outside its range can mean: for last night only, not for a night looked back at.
                    if let meaning = shownMeaning { MeaningNote(meaning: meaning) }
                    if let night, let trail {
                        SectionTitle(title: trail.nightTitle, note: trail.nightNote)
                        ZoomLink(kind: .recovery) {
                            VStack(spacing: 0) {
                                ForEach(night.measures.prefix(4)) { MeasureRow(measure: $0, calm: model.calm) }
                            }
                        }
                        SectionTitle(title: trail.restTitle, note: trail.restNote)
                        ForEach(night.measures.dropFirst(4)) { m in
                            ZoomLink(kind: m.kind == .load ? .load : .sleep) { MeasureRow(measure: m, calm: model.calm) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ZoomLink(kind: .daytime) { DayCardView(card: t.day, calm: model.calm) }
                        ZoomLink(kind: .vitals) { NightCardView(card: t.night, calm: model.calm) }
                        ForEach(t.context, id: \.self) { line in
                            Text(line).font(.footnote).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
                        }
                    }
                    .padding(.top, 28)
                }
                .buttonStyle(.plain)
                // Another night under the lens: numbers roll, the dots slide along their lines.
                .animation(reduceMotion ? nil : Animation.smooth(duration: 0.45).filmed, value: ago)
                .animation(reduceMotion ? nil : Animation.smooth(duration: 0.5).filmed, value: t.date)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
        // Back on the newest day (a refresh, a new morning): the lens returns with it.
        .onChange(of: model.shownDay) { _, day in
            if day == nil { ago = 0 }
        }
        .onChange(of: model.board?.day) { _, _ in ago = 0 }
    }
}

/// The scene at the top of Today: the last nights on the band of the usual range, the lens on one of them, and
/// that night in a headline and a sentence. The lens is the way to earlier nights.
struct TodayHero: View {
    @Environment(\.sceneTop) private var sceneTop
    @EnvironmentObject var model: AppModel
    let trail: Trail?
    let today: Today?
    @Binding var ago: Int
    let size: CGSize
    @State private var motion = SceneMotion()
    @State private var dragX: Double?
    @State private var grab = 0.0
    @AppStorage("lensHintSeen") private var hintSeen = false

    var body: some View {
        let nights = trail?.nights ?? []
        let geo = SceneGeometry.nights(size: size, positions: nights.map(\.position), top: sceneTop)
        let index = nights.count - 1 - ago
        let night = nights.indices.contains(index) ? nights[index] : nil
        let restX = geo.xs.indices.contains(index) ? geo.xs[index] : geo.x1
        HorizonScene(size: size, curve: geo.curve, dots: geo.dots, restX: restX, dragX: dragX, follow: true, rideFrom: geo.x0,
                     motion: motion) { lens, radius in
            let lx = Double(lens.x), ly = Double(lens.y), width = Double(size.width)
            if let trail, let night {
                // The band's name, out of the way while the lens and its label are over it.
                Text(trail.bandLabel).font(.system(size: 12)).foregroundStyle(Theme.label.opacity(0.62)).fixedSize()
                    .opacity(min(max((lx - 170) / 45, 0), 1))
                    .offset(x: 20, y: geo.centre - geo.half - 24)
                    .allowsHitTesting(false)
                // A touch on the trail brings the lens to that night.
                Color.clear.contentShape(Rectangle())
                    .frame(width: size.width, height: geo.half * 6.6)
                    .position(x: size.width / 2, y: geo.centre)
                    .onTapGesture(coordinateSpace: .named("hero")) { point in choose(geo.nearest(Double(point.x)), nights) }
                    .accessibilityHidden(true)
                let under = motion.turn(LensLabel.crowded(ly, top: sceneTop))
                if !hintSeen, nights.count > 1 {
                    // Under the lens, and under its label when that is there too.
                    Text(trail.hint).font(.system(size: 12)).foregroundStyle(Theme.label.opacity(0.62)).fixedSize()
                        .position(x: min(max(lx, 80), width - 80),
                                  y: max(ly + radius + 22 + 36 * under, geo.centre + geo.half + 20))
                        .allowsHitTesting(false)
                }
                LensLabel(text: night.when, lens: lens, radius: radius, width: width, under: under)
                Circle().fill(Color.white.opacity(0.001))
                    .frame(width: 96, height: 96)
                    .contentShape(Circle())
                    .position(lens)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("hero"))
                        .onChanged { g in
                            if dragX == nil { grab = Double(g.startLocation.x) - lx }
                            let x = min(max(Double(g.location.x) - grab, geo.x0), geo.x1)
                            dragX = x
                            if !hintSeen { hintSeen = true }
                            let now = nights.count - 1 - geo.nearest(x)
                            if now != ago {
                                ago = now
                                motion.nudge()
                            }
                        }
                        .onEnded { _ in
                            dragX = nil
                            show(nights)
                        })
                    .accessibilityElement()
                    .accessibilityLabel(model.tr ? "Seçili gece" : "Selected night")
                    .accessibilityValue("\(night.when), \(night.date). \(night.headline)")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: choose(index + 1, nights)
                        case .decrement: choose(index - 1, nights)
                        @unknown default: break
                        }
                    }
            }
        }
        .overlay(alignment: .bottom) {
            HeroWords(kicker: trail?.kicker ?? (model.tr ? "Toparlanma" : "Recovery"),
                      headline: night?.headline ?? today?.recovery.word ?? "", sentence: night?.sentence ?? today?.sentence)
        }
        .coordinateSpace(.named("hero"))
        .clipped()
        .sensoryFeedback(.selection, trigger: ago)
        #if DEBUG
        .task(id: nights.count) { await demo() }
        #endif
    }

    #if DEBUG
    /// The workflow's film (`-OLDemo 1`): the opening once more, then the lens taken back through the nights and
    /// returned the way a finger does it, for as long as the page is up. All of it in the film's slowed time.
    private func demo() async {
        let nights = trail?.nights ?? []
        guard ScreenshotMode.demo, nights.count > 10 else { return }
        let geo = SceneGeometry.nights(size: size, positions: nights.map(\.position), top: sceneTop)
        let last = nights.count - 1, slow = ScreenshotMode.slow
        try? await Task.sleep(for: .seconds(10))
        while !Task.isCancelled {
            motion = SceneMotion()
            try? await Task.sleep(for: .seconds(3.5 * slow))
            for (from, to, seconds) in [(last, last - 9, 3.0), (last - 9, last - 4, 1.8), (last - 4, last, 1.8)] {
                let steps = Int(seconds * 60)
                for step in 0...steps where !Task.isCancelled {
                    let u = Double(step) / Double(steps)
                    let x = geo.xs[from] + (geo.xs[to] - geo.xs[from]) * u * u * (3 - 2 * u)
                    dragX = x
                    if !hintSeen { hintSeen = true }
                    let now = last - geo.nearest(x)
                    if now != ago {
                        ago = now
                        motion.nudge()
                    }
                    try? await Task.sleep(for: .seconds(slow / 60))
                }
                dragX = nil
                show(nights)
                try? await Task.sleep(for: .seconds((to == last ? 2.5 : 1.6) * slow))
            }
        }
    }
    #endif

    /// The lens goes to night `i` of the trail.
    private func choose(_ i: Int, _ nights: [Trail.Night]) {
        guard !nights.isEmpty else { return }
        ago = nights.count - 1 - min(max(i, 0), nights.count - 1)
        if !hintSeen { hintSeen = true }
        show(nights)
    }

    /// The cards under the rows, and the pages behind them, follow the lens once it rests.
    private func show(_ nights: [Trail.Night]) {
        let i = nights.count - 1 - ago
        guard nights.indices.contains(i) else { return }
        model.showDay(ago == 0 ? nil : nights[i].day)
    }
}

/// Beside the settings button while an earlier night is under the lens.
struct BackToToday: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).scaledFont(15, .semibold).foregroundStyle(Theme.label).padding(.horizontal, 14).frame(height: 40)
        }
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}

/// What Recovery says while it has no word: the nights counted towards the range, the parts that still work, a note.
struct RecoveryNotes: View {
    let card: Today.RecoveryCard

    var body: some View {
        if card.progress != nil || card.parts != nil || card.note != nil {
            VStack(alignment: .leading, spacing: 10) {
                if let n = card.progress { CalibrationDots(done: n, text: card.progressText) }
                if let parts = card.parts { PartsList(parts: parts) }
                if let note = card.note {
                    Text(note).scaledFont(13).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 14)
        }
    }
}

/// Under the hero on a night outside its usual range: what that can come from, how often it happens, when it counts.
struct MeaningNote: View {
    let meaning: Trail.Meaning

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(meaning.title).scaledFont(13, .semibold).foregroundStyle(Theme.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(meaning.lines, id: \.self) { line in
                Text(line).scaledFont(15).lineSpacing(2).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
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

/// A card: the night a shade lighter, rounded, with a hairline round it.
struct DesignCard<Content: View>: View {
    var radius: CGFloat = 24
    var padding: EdgeInsets = EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

// MARK: - Recovery

/// How the usual range is drawn: solid, a provisional one dashed while it calibrates, nothing without data.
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

/// The arc's geometry on the onboarding pages: −3 on the left, +3 on the right.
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

/// Calibrating: one dot per night of the 14 the range needs (design B_States).
struct CalibrationDots: View {
    let done: Int
    let text: String?

    var body: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<14, id: \.self) { i in
                    Circle()
                        .fill(i < done ? Theme.usual : Color.clear)
                        .overlay(Circle().stroke(i < done ? Theme.usual : Color.white.opacity(0.18), lineWidth: 1.5))
                        .frame(width: 10, height: 10)
                }
            }
            .accessibilityHidden(true)
            Spacer()
            if let text {
                Text(text).scaledFont(12).monospacedDigit().foregroundStyle(Theme.label)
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
                        .foregroundStyle(part.works ? Theme.accentLight : Theme.secondary)
                    Text(part.text).scaledFont(12).foregroundStyle(part.works ? Theme.soft : Theme.secondary)
                }
            }
        }
    }
}

extension String {
    /// "alışılmış" → "Alışılmış".
    func capitalizedFirst(_ lang: Language) -> String { prefix(1).uppercased(with: Locale(identifier: lang.rawValue)) + dropFirst() }
}

// MARK: - Sleep and Load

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
        case .deep: return Theme.mark
        case .rem: return Theme.mark.opacity(0.30)
        case .awake: return Theme.above.opacity(0.9)
        default: return Theme.mark.opacity(0.58)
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
                    Text(card.value).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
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
                    .fill(Theme.usual.opacity(0.22))
                }
                ForEach(chart.workouts.indices, id: \.self) { i in
                    let s = chart.workouts[i]
                    RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06))
                        .frame(width: max(x(s.to) - x(s.from), 2), height: plot)
                        .offset(x: x(s.from))
                    Text(chart.workoutLabel).scaledFont(10).foregroundStyle(Theme.secondary)
                        .fixedSize()
                        .position(x: (x(s.from) + x(s.to)) / 2, y: plot + 8)
                }
                ForEach(chart.above.indices, id: \.self) { i in
                    let s = chart.above[i]
                    RoundedRectangle(cornerRadius: 6).fill(Theme.above.opacity(0.16))
                        .frame(width: max(x(s.to) - x(s.from), 2), height: plot)
                        .offset(x: x(s.from))
                }
                ForEach(chart.line.indices, id: \.self) { i in
                    let run = chart.line[i]
                    Path { p in p.addLines(run.map { CGPoint(x: x($0.hour), y: y($0.value)) }) }
                        .stroke(Theme.label, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    ForEach(run.indices, id: \.self) { k in
                        if chart.above.contains(where: { $0.from <= run[k].hour && run[k].hour <= $0.to }) {
                            Circle().fill(Theme.above).frame(width: 7, height: 7)
                                .shadow(color: Theme.above.opacity(0.6), radius: 4)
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
                    .scaledFont(13)
                    .foregroundStyle(card.attention ? Theme.above : Theme.usual)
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
            Text(tile.label).scaledFont(12).foregroundStyle(Theme.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if calm {
                    Text(usual.map { $0 ? (model.tr ? "Alışılmış" : "Usual") : (model.tr ? "Dışarıda" : "Outside") } ?? "–")
                        .scaledFont(15).foregroundStyle(usual == false ? Theme.above : Theme.label)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(tile.value ?? "–").scaledFont(19, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    if !tile.unit.isEmpty {
                        Text(tile.unit).scaledFont(10).foregroundStyle(Theme.secondary).lineLimit(1)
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
                    RoundedRectangle(cornerRadius: 3).fill(Theme.usual.opacity(0.24))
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
