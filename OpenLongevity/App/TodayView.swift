import Engine
import Presentation
import SwiftUI

struct TodayView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Screen(model.tr ? "Bugün" : "Today") {
            if let t = model.board?.today {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.date).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
                    if let updated = t.updated {
                        Text(updated).font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
                Text(t.sentence)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                RecoveryCardView(card: t.recovery, title: model.tr ? "Toparlanma" : "Recovery")
                SleepCardView(card: t.sleep, title: model.tr ? "Uyku" : "Sleep")
                LoadCardView(card: t.load, title: model.tr ? "Yük" : "Load")
                LineCard(title: model.tr ? "Gece vitalleri" : "Night vitals", line: t.vitals)
                LineCard(title: model.tr ? "Gün içi" : "Daytime", line: t.daytime)
                ForEach(t.context, id: \.self) { line in
                    Text(line).font(.footnote).foregroundStyle(Theme.secondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

struct RecoveryCardView: View {
    let card: Today.RecoveryCard
    let title: String

    var body: some View {
        Card(glow: Theme.purple) {
            Caption(text: title)
            RecoveryArc(position: card.position)
                .frame(height: 120)
                .overlay(alignment: .bottom) {
                    Text(card.word)
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Theme.label)
                        .padding(.bottom, 4)
                }
            Text(card.evidence)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(card.chips, id: \.name) { chip in
                    ChipView(chip: chip)
                }
            }
        }
    }
}

/// The arc: −3 on the left, +3 on the right, the usual range (−1…1) as a band, tonight as a dot.
struct RecoveryArc: View {
    let position: Double?

    var body: some View {
        GeometryReader { g in
            let radius = min(g.size.width / 2, g.size.height) - 12
            let center = CGPoint(x: g.size.width / 2, y: g.size.height - 4)
            ZStack {
                ArcShape(from: 180, to: 360, radius: radius, center: center)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                ArcShape(from: Self.angle(-1), to: Self.angle(1), radius: radius, center: center)
                    .stroke(Theme.purple.opacity(0.55), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                if let p = position {
                    let a = Self.angle(p) * .pi / 180
                    Circle()
                        .fill(Color.white)
                        .frame(width: 20, height: 20)
                        .shadow(color: .white.opacity(0.7), radius: 8)
                        .position(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
                }
            }
        }
    }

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

    var color: Color {
        switch chip.zone {
        case .usual: return Theme.purpleText
        case .near: return Theme.soft
        case .far: return Theme.attentionText
        case nil: return Theme.secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(chip.name).font(.caption.weight(.bold)).foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(chip.value ?? "–").font(.title3.weight(.heavy)).monospacedDigit().foregroundStyle(color)
                Text(chip.unit).font(.caption2).foregroundStyle(Theme.secondary)
            }
            if let usual = chip.usual {
                Text(usual).font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SleepCardView: View {
    let card: Today.SleepCard
    let title: String

    var body: some View {
        Card(glow: Theme.sleep) {
            Caption(text: title)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                BigNumber(text: card.duration ?? "–", size: 34, color: Theme.label)
                if let typical = card.typical {
                    Text(typical).font(.footnote.weight(.semibold)).foregroundStyle(Theme.sleep)
                }
            }
            Text(card.sentence).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LoadCardView: View {
    let card: Today.LoadCard
    let title: String

    var body: some View {
        Card(glow: Theme.load) {
            Caption(text: title)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                BigNumber(text: card.today ?? "–", size: 34)
                if let range = card.todayRange {
                    Text(range).font(.footnote.weight(.semibold)).foregroundStyle(Theme.load)
                }
            }
            if let week = card.week {
                Text(week).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            if let advice = card.advice {
                Text(advice).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct LineCard: View {
    let title: String
    let line: Today.Line

    var body: some View {
        Card {
            Caption(text: title)
            HStack(alignment: .top, spacing: 8) {
                if line.attention {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.attention)
                }
                Text(line.text)
                    .font(.footnote)
                    .foregroundStyle(line.attention ? Theme.attentionText : Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
