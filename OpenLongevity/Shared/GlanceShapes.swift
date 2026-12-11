import SwiftUI
import WidgetKit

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

/// Seven days of load as bars in the charts' pale tone; today, still going, is the bright one.
struct LoadBars: View {
    let days: [Double?]

    var body: some View {
        let top = max(days.compactMap { $0 }.max() ?? 1, 1)
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                    UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 3)
                        .fill(i == days.count - 1 ? Theme.mark : Theme.mark.opacity(0.36))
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

/// A row's line bent round for the lock screen's circle and the watch face: open at the bottom, the usual range
/// bright, the night as a dot. Shares along the line run from 0 to 1.
struct RangeRing: View {
    let from: Double?
    let to: Double?
    let dot: Double?

    static func angle(_ share: Double) -> Double { -225 + min(max(share, 0), 1) * 270 }

    func arc(_ a: Double, _ b: Double, in rect: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
                 startAngle: .degrees(Self.angle(a)), endAngle: .degrees(Self.angle(b)), clockwise: false)
        return p
    }

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            let r = min(rect.width, rect.height) / 2
            ZStack {
                arc(0, 1, in: rect).stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                if let from, let to {
                    arc(from, to, in: rect).stroke(Color.white.opacity(0.95), style: StrokeStyle(lineWidth: 5))
                        .widgetAccentable()
                }
                if let dot {
                    let a = Self.angle(dot) * .pi / 180
                    Circle().fill(Color.white).overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: 1.5))
                        .frame(width: 9, height: 9)
                        .position(x: rect.midX + r * cos(a), y: rect.midY + r * sin(a))
                }
            }
        }
    }
}

// MARK: - Rows against their own range

/// A row's mark: a dot inside the usual range, a triangle pointing up over it, down under it.
struct StateMark: Shape {
    let side: Int?

    func path(in rect: CGRect) -> Path {
        var p = Path()
        switch side {
        case 1:
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        case -1:
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        default:
            p.addEllipse(in: rect)
        }
        return p
    }
}

extension Theme {
    /// A value against its own usual range. Always beside a mark and a word.
    static func state(_ side: Int?) -> Color {
        switch side {
        case 1: return above
        case -1: return below
        case 0: return usual
        default: return secondary
        }
    }
}

/// A row's line on a widget: thin all the way, thick over the usual range, the night's dot on it.
struct MarkLine: View {
    let from: Double?
    let to: Double?
    let dot: Double?
    var color: Color = Theme.usual
    var weight: CGFloat = 5

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, y = g.size.height / 2
            ZStack {
                Capsule().fill(Theme.track).frame(width: w, height: 2).position(x: w / 2, y: y)
                if let from, let to {
                    Capsule().fill(Theme.usual)
                        .frame(width: max((to - from) * w, 2), height: weight)
                        .position(x: (from + to) / 2 * w, y: y)
                        .widgetAccentable()
                }
                if let dot {
                    Circle().fill(.white)
                        .overlay(Circle().stroke(color, lineWidth: 1.5).padding(-2.5))
                        .frame(width: weight + 4, height: weight + 4)
                        .position(x: min(max(dot * w, weight), w - weight), y: y)
                }
            }
        }
    }
}

/// The band and the trail on a widget: the last nights against the usual range (0 its middle, ±1 its edges), the
/// newest as the bright dot. Drawn flat: a widget is a still picture.
struct HorizonGlance: View {
    let trail: [Double?]
    var tint: Color = Theme.usual

    var body: some View {
        Canvas { context, size in
            let n = trail.count, w = Double(size.width), h = Double(size.height)
            let centre = h * 0.5, half = h * 0.17
            // The band as light: brightest along its middle, soft at its two edges, a little spilling past them.
            let reach = half * 2.2
            func place(_ fromMiddle: Double) -> Double { 0.5 + fromMiddle / (reach * 2) }
            let light = Gradient(stops: [
                .init(color: tint.opacity(0), location: 0),
                .init(color: tint.opacity(0.07), location: place(-half * 1.25)),
                .init(color: tint.opacity(0.25), location: place(-half * 0.9)),
                .init(color: tint.opacity(0.36), location: 0.5),
                .init(color: tint.opacity(0.25), location: place(half * 0.9)),
                .init(color: tint.opacity(0.07), location: place(half * 1.25)),
                .init(color: tint.opacity(0), location: 1),
            ])
            context.fill(Path(CGRect(x: 0, y: centre - reach, width: w, height: reach * 2)),
                         with: .linearGradient(light, startPoint: CGPoint(x: 0, y: centre - reach), endPoint: CGPoint(x: 0, y: centre + reach)))
            guard n > 0 else { return }
            func x(_ i: Int) -> Double { n > 1 ? 6 + (w - 20) * Double(i) / Double(n - 1) : w - 14 }
            func y(_ p: Double) -> Double { centre - min(max(p, -2.6), 2.6) * half }
            // The nights as one smooth line; a night without a place breaks it.
            var runs: [[CGPoint]] = [[]]
            for (i, p) in trail.enumerated() {
                if let p {
                    runs[runs.count - 1].append(CGPoint(x: x(i), y: y(p)))
                } else if !runs[runs.count - 1].isEmpty {
                    runs.append([])
                }
            }
            var path = Path()
            for run in runs where run.count > 1 {
                path.move(to: run[0])
                for i in 0..<(run.count - 1) {
                    let p0 = run[max(i - 1, 0)], p1 = run[i], p2 = run[i + 1], p3 = run[min(i + 2, run.count - 1)]
                    path.addCurve(to: p2,
                                  control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                                  control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
                }
            }
            context.stroke(path, with: .color(.white.opacity(0.88)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            for (i, p) in trail.enumerated() {
                guard let p else { continue }
                let newest = i == n - 1, r = newest ? 3.5 : 1.5
                if newest {
                    // The glass on last night, as a ring.
                    let lens = Path(ellipseIn: CGRect(x: x(i) - 10, y: y(p) - 10, width: 20, height: 20))
                    context.fill(lens, with: .color(.white.opacity(0.14)))
                    context.stroke(lens, with: .color(.white.opacity(0.55)), lineWidth: 1)
                }
                context.fill(Path(ellipseIn: CGRect(x: x(i) - r, y: y(p) - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(newest ? 1 : 0.6)))
            }
        }
    }
}
