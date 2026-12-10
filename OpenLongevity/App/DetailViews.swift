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
        if let board = model.board {
            switch kind {
            case .recovery: RecoveryDetailView(d: board.details.recovery, hero: board.today.hero)
            case .sleep: SleepDetailView(d: board.details.sleep)
            case .load: LoadDetailView(d: board.details.load)
            case .daytime: DaytimeDetailView(d: board.details.daytime)
            case .vitals: VitalsDetailView(d: board.details.vitals)
            }
        } else {
            ProgressView()
        }
    }
}

/// A pushed page: the system back button, the date as the bar's title, then a line and a big title.
struct DetailScreen<Content: View>: View {
    let title: String
    let subtitle: String
    let date: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(subtitle).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                    Text(title).font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.label)
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(ScreenBackground())
        .navigationTitle(date ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // The tab's own page hides the bar; this page keeps it for the back button and the swipe back.
        .toolbar(.visible, for: .navigationBar)
    }
}

// MARK: - Shared pieces

struct Note: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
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
                    Text(items[i].1).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

struct FactsRow: View {
    let facts: [Details.Fact]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(facts.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    Text(facts[i].value).font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                    Text(facts[i].label).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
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
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A value on one scale: the track, the usual band, the value as a dot.
struct ScaleBar: View {
    let value: Double?
    let band: [Double]?
    let color: Color
    var labels: [String] = []

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track).frame(height: 8)
                    if let b = band, b.count == 2 {
                        Capsule().fill(color.opacity(0.45))
                            .frame(width: max((b[1] - b[0]) * w, 4), height: 8)
                            .offset(x: b[0] * w)
                    }
                    if let v = value {
                        Circle().fill(.white)
                            .overlay(Circle().stroke(Theme.card, lineWidth: 3))
                            .frame(width: 16, height: 16)
                            .shadow(color: color.opacity(0.8), radius: 6)
                            .offset(x: min(max(v, 0), 1) * w - 8)
                    }
                }
                .frame(height: 16)
            }
            .frame(height: 16)
            if !labels.isEmpty {
                HStack {
                    ForEach(labels.indices, id: \.self) { i in
                        Text(labels[i]).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
                        if i < labels.count - 1 { Spacer() }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A short series over its usual band: dots outside the band orange, the last one white.
struct BandSeries: View {
    let series: Details.Series
    var mean: [Double?]? = nil
    var dots = true

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let n = series.points.count
            let x = { (i: Int) in 4 + Double(i) * (w - 8) / Double(max(n - 1, 1)) }
            let y = { (v: Double) in 4 + (1 - v) * (h - 8) }
            ZStack(alignment: .topLeading) {
                if let lo = series.bandLow, let hi = series.bandHigh {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.purple.opacity(0.20))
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
                            Circle()
                                .fill(last ? Color.white : (out ? Theme.attention : Theme.soft.opacity(0.85)))
                                .frame(width: last ? 8 : 5, height: last ? 8 : 5)
                                .position(x: x(i), y: y(v))
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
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

struct RecoveryDetailView: View {
    let d: Details.RecoveryDetail
    let hero: Today.Hero

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard(glow: Theme.purple, glowCenter: UnitPoint(x: 0.5, y: 0.18), glowStrength: 0.30, radius: 26) {
                HeroArc(position: d.position, word: d.word, evidence: d.evidence, below: hero.below, above: hero.above)
                    .frame(width: 300, height: 176)
                    .frame(maxWidth: .infinity)
                if d.legend.count == 3 {
                    Legend(items: [(Theme.purple, d.legend[0]), (Theme.purple.opacity(0.30), d.legend[1]),
                                   (Color(hex: 0x252936), d.legend[2])])
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            DesignCard {
                HStack {
                    Caption(text: d.inputsTitle)
                    Spacer()
                    Legend(items: [(Theme.purple.opacity(0.35), d.inputsLegend)])
                }
                ForEach(d.inputs.indices, id: \.self) { i in
                    InputRowView(row: d.inputs[i]).padding(.top, 12)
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
                    Text(night.summary).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.soft).padding(.top, 8)
                    NightCurveView(curve: night).frame(height: 130).padding(.top, 8)
                }
            }
            DesignCard {
                Caption(text: d.contextTitle)
                Text(d.sleepName).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.label).padding(.top, 8)
                Text(d.sleepSentence).font(.system(size: 14)).foregroundStyle(Theme.soft).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                SleepBars(bars: d.sleepBars, typical: d.sleepTypical, labels: d.dayLabels)
                    .frame(height: 86)
                    .padding(.top, 10)
                if let evening = d.evening {
                    Text(d.eveningName).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.label).padding(.top, 12)
                    Text(evening).font(.system(size: 14)).foregroundStyle(Theme.soft).padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Note(text: d.contextNote).padding(.top, 10)
            }
            DesignCard {
                HStack {
                    Caption(text: d.monthTitle)
                    Spacer()
                    if d.monthLegend.count == 2 {
                        Legend(items: [(Theme.label, d.monthLegend[0]), (Theme.purple.opacity(0.35), d.monthLegend[1])])
                    }
                }
                BandSeries(series: d.month, mean: d.monthMean).frame(height: 110).padding(.top, 10)
                Note(text: d.monthNote).padding(.top, 8)
            }
            HowCard(title: d.howTitle, text: d.how)
        }
    }
}

struct InputRowView: View {
    let row: Details.InputRow

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(row.value ?? "–").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                    Text(row.unit).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                }
                if let range = row.range {
                    Text(range).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1)
                }
                if let tag = row.tag {
                    Text(tag)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(row.zone == .far ? Theme.attentionText : Theme.purpleText)
                        .padding(.top, 2)
                }
            }
            .frame(width: 112, alignment: .leading)
            BandSeries(series: row.series).frame(height: 62)
        }
    }
}

/// Heart rate through the night in 5-minute medians over the deep-sleep stretches.
struct NightCurveView: View {
    let curve: Details.NightCurve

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
                Text(curve.onset).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
                    .position(x: 16, y: h + 10)
                Text(curve.wake).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
                    .position(x: w - 16, y: h + 10)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Seven nights' sleep as bars, the typical night as a dashed line.
struct SleepBars: View {
    let bars: [Double?]
    let typical: Double?
    let labels: [String]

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
                        Text(labels[i]).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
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
        .accessibilityHidden(true)
    }
}

// MARK: - Sleep

struct SleepDetailView: View {
    let d: Details.SleepDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard(glow: Theme.sleep, glowStrength: 0.22) {
                Caption(text: d.durationLabel)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(d.duration ?? "–").font(.system(size: 48, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.label)
                    Text(d.unit).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.secondary)
                    Spacer()
                    Text(d.word).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.label)
                }
                .padding(.top, 2)
                Text(d.sentence).font(.system(size: 14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                ScaleBar(value: d.scaleValue, band: d.scaleBand, color: Theme.sleep, labels: d.scaleLabels).padding(.top, 12)
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            if !d.stageRows.isEmpty {
                DesignCard {
                    HStack {
                        Caption(text: d.stagesTitle)
                        Spacer()
                        Text(d.stagesTag).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                    }
                    StagesBar(stages: d.stages).frame(height: 54).padding(.top, 10)
                    ForEach(d.stageRows.indices, id: \.self) { i in
                        let row = d.stageRows[i]
                        HStack {
                            Circle().fill(StagesBar.color(row.stage)).frame(width: 8, height: 8)
                            Text(row.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.label)
                            Spacer()
                            Text(row.duration).font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                            Text(row.share).font(.system(size: 13)).monospacedDigit().foregroundStyle(Theme.secondary)
                                .frame(width: 84, alignment: .trailing)
                        }
                        .padding(.top, 10)
                    }
                    Note(text: d.stagesNote).padding(.top, 10)
                }
            }
            DesignCard {
                HStack {
                    Caption(text: d.windowsTitle)
                    Spacer()
                    if d.windowsLegend.count == 2 {
                        Legend(items: [(Theme.sleep, d.windowsLegend[0]), (Theme.purple.opacity(0.4), d.windowsLegend[1])])
                    }
                }
                WindowsChart(windows: d.windows, bedtime: d.bedtime, labels: d.windowsLabels)
                    .frame(height: Double(d.windows.count) * 11 + 22)
                    .padding(.top, 10)
                Note(text: d.windowsNote).padding(.top, 8)
            }
            NavigationLink(value: DetailKind.vitals) {
                DesignCard {
                    HStack {
                        Caption(text: d.vitalsTitle)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.secondary)
                    }
                    Text(d.vitals).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.soft).padding(.top, 6)
                }
            }
            .buttonStyle(.plain)
            HowCard(title: d.howTitle, text: d.how)
        }
    }
}

/// Fourteen nights on a clock from 18:00 to 18:00, tonight's bedtime window behind them.
struct WindowsChart: View {
    let windows: [Details.Window?]
    let bedtime: Details.Window?
    let labels: [String]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, rows = Double(max(windows.count, 1)), h = g.size.height - 18
            let x = { (hour: Double) in min(max(hour, 0), 24) / 24 * w }
            let row = h / rows
            ZStack(alignment: .topLeading) {
                ForEach(0..<4, id: \.self) { k in
                    Path { p in
                        p.move(to: CGPoint(x: x(Double(k) * 6), y: 0))
                        p.addLine(to: CGPoint(x: x(Double(k) * 6), y: h))
                    }
                    .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                }
                if let b = bedtime {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.purple.opacity(0.28))
                        .frame(width: max(x(b.to) - x(b.from), 2), height: h)
                        .offset(x: x(b.from))
                }
                ForEach(windows.indices, id: \.self) { i in
                    if let win = windows[i] {
                        Capsule()
                            .fill(i == windows.count - 1 ? Theme.sleep : Theme.sleep.opacity(0.55))
                            .frame(width: max(x(win.to) - x(win.from), 2), height: max(row - 4, 3))
                            .offset(x: x(win.from), y: Double(i) * row + 2)
                    }
                }
                ForEach(labels.indices, id: \.self) { k in
                    Text(labels[k]).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
                        .position(x: min(max(x(Double(k) * 6), 8), w - 8), y: h + 10)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Vitals

struct VitalsDetailView: View {
    let d: Details.VitalsDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: d.date) {
            DesignCard(glow: Theme.purple, glowStrength: 0.18) {
                Text(d.sentence).font(.system(size: 19, weight: .bold)).foregroundStyle(Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                Label(d.flag, systemImage: d.flagged ? "exclamationmark.triangle.fill" : "checkmark.circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(d.flagged ? Theme.attentionText : Theme.secondary)
                    .padding(.top, 8)
                if let note = d.flagNote {
                    Text(note).font(.system(size: 13)).foregroundStyle(Theme.soft).padding(.top, 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(d.drift, id: \.self) { line in
                    Label(line, systemImage: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.attentionText)
                        .padding(.top, 4)
                }
            }
            ForEach(d.rows.indices, id: \.self) { i in
                let row = d.rows[i]
                DesignCard {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(row.label).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.label)
                        Spacer()
                        Text(row.value ?? "–").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                        if !row.unit.isEmpty {
                            Text(row.unit).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                        }
                    }
                    BandSeries(series: row.series).frame(height: 64).padding(.top, 8)
                    Text(row.note).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.secondary).padding(.top, 6)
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
            DesignCard(glow: Theme.load, glowStrength: 0.22) {
                Caption(text: d.label)
                HStack(alignment: .firstTextBaseline) {
                    Text(d.value ?? "–").font(.system(size: 48, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.label)
                    Spacer()
                    Text(d.word).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.label)
                }
                if let advice = d.advice {
                    Text(advice).font(.system(size: 14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                ScaleBar(value: d.scaleValue, band: d.scaleBand, color: Theme.load).padding(.top, 12)
                FactsRow(facts: d.facts).padding(.top, 12)
            }
            DesignCard {
                Caption(text: d.todayTitle)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(d.todayValue ?? "–").font(.system(size: 28, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.label)
                    if let range = d.todayRange {
                        Text(range).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                }
                .padding(.top, 4)
                ScaleBar(value: d.todayScale, band: d.todayBand, color: Theme.load).padding(.top, 8)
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
                WeekBars(workouts: d.weekWorkouts, outside: d.weekOutside, labels: d.weekLabels)
                    .frame(height: 120)
                    .padding(.top, 10)
            }
            DesignCard {
                HStack {
                    Caption(text: d.workoutsTitle)
                    Spacer()
                    Text(d.workoutsTag).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                }
                if d.workouts.isEmpty {
                    Note(text: d.noWorkouts).padding(.top, 8)
                }
                ForEach(d.workouts.indices, id: \.self) { i in
                    let w = d.workouts[i]
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.label)
                                Text(w.meta).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            if let load = w.load {
                                Text(load).font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                            }
                        }
                        if let zones = w.zones { ZonesBar(minutes: zones).frame(height: 6) }
                    }
                    .padding(.top, 12)
                }
            }
            DesignCard {
                HStack {
                    Caption(text: d.weeksTitle)
                    Spacer()
                    Legend(items: [(Theme.purple.opacity(0.35), d.weeksLegend)])
                }
                BandSeries(series: d.weeks).frame(height: 100).padding(.top, 10)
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
                        Text(labels[i]).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
                            .position(x: slot * (Double(i) + 0.5), y: h + 10)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Minutes in the watch's five heart-rate zones.
struct ZonesBar: View {
    let minutes: [Double]
    static let colors = [Color(hex: 0x3A4255), Color(hex: 0x2F5FC4), Theme.load, Theme.purple, Theme.healthspan]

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
        .accessibilityHidden(true)
    }
}

// MARK: - Daytime

struct DaytimeDetailView: View {
    let d: Details.DaytimeDetail

    var body: some View {
        DetailScreen(title: d.title, subtitle: d.subtitle, date: nil) {
            DesignCard {
                Text(d.sentence).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                FactsRow(facts: d.facts).padding(.top, 10)
                if let chart = d.chart {
                    DayChartView(chart: chart).frame(height: 170).padding(.top, 12)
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
                            Text(e.time).font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(Theme.label)
                            Spacer()
                            Text(e.mean).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.attentionText)
                        }
                        Text(e.note).font(.system(size: 13)).foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 10)
                }
                if let note = d.workoutNote { Note(text: note).padding(.top, 10) }
            }
            DesignCard {
                Caption(text: d.monthTitle)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(d.monthValue ?? "–").font(.system(size: 28, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.label)
                    if let detail = d.monthDetail {
                        Text(detail).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                }
                .padding(.top, 4)
                BandSeries(series: d.month).frame(height: 90).padding(.top, 8)
                Note(text: d.monthNote).padding(.top, 8)
            }
            Note(text: d.footer).padding(.horizontal, 4)
        }
    }
}
