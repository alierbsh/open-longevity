import SwiftUI

/// Shapes the widgets, the complications and the watch app share.

/// An arc between two points of the −3…3 scale. `sweep` 180 is the semicircle over the top; 270 the
/// lock-screen gauge open at the bottom.
struct ScaleArc: Shape {
    let from: Double, to: Double, sweep: Double

    static func angle(_ x: Double, sweep: Double) -> Double {
        let share = (min(max(x, -3), 3) + 3) / 6
        return sweep == 180 ? 180 + share * 180 : -225 + share * 270
    }

    func path(in rect: CGRect) -> Path {
        let r = sweep == 180 ? min(rect.width / 2, rect.height) : min(rect.width, rect.height) / 2
        let c = sweep == 180 ? CGPoint(x: rect.midX, y: rect.maxY) : CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .degrees(Self.angle(from, sweep: sweep)),
                 endAngle: .degrees(Self.angle(to, sweep: sweep)), clockwise: false)
        return p
    }
}

/// The recovery semicircle of the design: track, the ±2 band faint, the usual range (±1) bright, the night as a dot.
struct WidgetArc: View {
    let position: Double?
    let width: CGFloat
    let dot: CGFloat

    var body: some View {
        GeometryReader { g in
            let rect = CGRect(origin: .zero, size: g.size).insetBy(dx: width / 2, dy: width / 2)
            ZStack {
                ScaleArc(from: -3, to: 3, sweep: 180).path(in: rect)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: width, lineCap: .round))
                ScaleArc(from: -2, to: 2, sweep: 180).path(in: rect)
                    .stroke(Theme.accent.opacity(0.34), style: StrokeStyle(lineWidth: width))
                ScaleArc(from: -1, to: 1, sweep: 180).path(in: rect)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: width))
                    .shadow(color: Theme.accent.opacity(0.8), radius: 6)
                if let p = position {
                    let r = min(rect.width / 2, rect.height)
                    let a = ScaleArc.angle(p, sweep: 180) * .pi / 180
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                        .frame(width: dot * 2, height: dot * 2)
                        .shadow(color: .white.opacity(0.8), radius: 5)
                        .position(x: rect.midX + r * cos(a), y: rect.maxY + r * sin(a))
                }
            }
        }
    }
}

/// Seven days of load as bars, today lighter.
struct LoadBars: View {
    let days: [Double?]

    var body: some View {
        let top = max(days.compactMap { $0 }.max() ?? 1, 1)
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                    UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 3)
                        .fill(i == days.count - 1 ? Theme.load.opacity(0.45) : Theme.load)
                        .frame(height: max(g.size.height * 0.06, g.size.height * (v ?? 0) / top))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// The lock-screen and complication gauge: the −3…3 scale open at the bottom, the usual range bright,
/// the night as a dot.
struct GaugeRing: View {
    let position: Double?

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            let r = min(rect.width, rect.height) / 2
            ZStack {
                ScaleArc(from: -3, to: 3, sweep: 270).path(in: rect)
                    .stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                ScaleArc(from: -1, to: 1, sweep: 270).path(in: rect)
                    .stroke(Color.white.opacity(0.95), style: StrokeStyle(lineWidth: 5))
                if let p = position {
                    let a = ScaleArc.angle(p, sweep: 270) * .pi / 180
                    Circle().fill(Color.white).overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: 1.5))
                        .frame(width: 9, height: 9)
                        .position(x: rect.midX + r * cos(a), y: rect.midY + r * sin(a))
                }
            }
        }
    }
}
