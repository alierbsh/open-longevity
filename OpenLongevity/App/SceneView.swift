import Presentation
import SwiftUI

/// Where the nights, the band and the lens sit in a hero of a given size. The shader (Scene.metal) and the views
/// read the same numbers: `samples` points across the width, four numbers each (the trail's y, the band's centre,
/// its half height, the trail's brightness).
enum SceneGeometry {
    static let samples = 96

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }

    /// A smooth curve through evenly spaced values.
    static func catmullRom(_ v: [Double], _ u: Double) -> Double {
        guard let lastValue = v.last else { return 0 }
        guard v.count > 1 else { return lastValue }
        let i = min(max(Int(u.rounded(.down)), 0), v.count - 2), t = u - Double(i)
        func y(_ k: Int) -> Double { v[min(max(k, 0), v.count - 1)] }
        let p0 = y(i - 1), p1 = y(i), p2 = y(i + 1), p3 = y(i + 2)
        return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)
    }

    /// One channel of the curve at `x`, through the same cubic B-spline the shader uses.
    static func sample(_ p: [Float], _ x: Double, width: Double, channel: Int) -> Double {
        let n = p.count / 4
        guard n >= 4, width > 0 else { return 0 }
        let u = min(max(x / width, 0), 1) * Double(n - 1), i = u.rounded(.down), f = u - i, f2 = f * f, f3 = f2 * f
        func t(_ k: Int) -> Double { Double(p[min(max(Int(i) + k, 0), n - 1) * 4 + channel]) }
        return (t(-1) * (1 - 3 * f + 3 * f2 - f3) + t(0) * (4 - 6 * f2 + 3 * f3) + t(1) * (1 + 3 * f + 3 * f2 - 3 * f3) + t(2) * f3) / 6
    }

    // MARK: Today

    struct Nights {
        var curve: [Float]
        var dots: [Float]
        /// Each night's place on the trail, oldest first; no y for a night without a position.
        var xs: [Double]
        var ys: [Double?]
        var x0: Double
        var x1: Double
        /// The band: its centre line and half height (one spread of the usual range).
        var centre: Double
        var half: Double

        func nearest(_ x: Double) -> Int {
            guard xs.count > 1 else { return 0 }
            return min(max(Int(((x - x0) / (x1 - x0) * Double(xs.count - 1)).rounded()), 0), xs.count - 1)
        }
    }

    /// The last nights on the band: 0 its middle, ±1 its edges. Beyond an edge a night is drawn ever closer to a
    /// limit and never past it, so that the lens on the farthest night still clears the page's title row, which
    /// ends at `top`, and the words at the scene's foot.
    static func nights(size: CGSize, positions: [Double?], top: Double) -> Nights {
        let w = Double(size.width), h = Double(size.height), n = positions.count
        let x1 = max(w - 96, 60), x0 = n > 1 ? 28.0 : x1
        let centre = (h * 0.40).rounded(), half = min(max(h * 0.072, 34), 44).rounded()
        let xs = (0..<n).map { n > 1 ? x0 + (x1 - x0) * Double($0) / Double(n - 1) : x1 }
        // The spreads beyond the edge there is room for: the lens reaches 44 points round its night, and a little
        // air stays between it and the title row.
        let room = min(max((centre - half - top - 48) / half, 0.4), 1.2)
        func reach(_ p: Double) -> Double {
            let far = abs(p) - 1
            return far <= 0 ? p : (p < 0 ? -1 : 1) * (1 + room * (1 - exp(-far / room)))
        }
        let ys = positions.map { $0.map { centre - reach($0) * half } }
        // A night without a position borrows from its neighbours so the curve stays smooth; no trail is drawn there.
        var filled = [Double](repeating: centre, count: n)
        for i in 0..<n {
            if let y = ys[i] { filled[i] = y; continue }
            let before = (0..<i).last { ys[$0] != nil }, after = ((i + 1)..<n).first { ys[$0] != nil }
            if let b = before, let a = after, let yb = ys[b], let ya = ys[a] {
                filled[i] = yb + (ya - yb) * Double(i - b) / Double(a - b)
            } else if let b = before, let yb = ys[b] {
                filled[i] = yb
            } else if let a = after, let ya = ys[a] {
                filled[i] = ya
            }
        }
        var curve = [Float](repeating: 0, count: samples * 4)
        for k in 0..<samples {
            let x = w * Double(k) / Double(samples - 1)
            let u = n > 1 ? (x - x0) / (x1 - x0) * Double(n - 1) : 0
            let inside = min(max(u, 0), Double(max(n - 1, 0)))
            var bright = 0.0
            if n > 1, u > -0.4, u < Double(n - 1) + 0.06 {
                let i = min(Int(inside.rounded(.down)), n - 1), j = min(i + 1, n - 1)
                if ys[i] != nil, ys[j] != nil { bright = (0.2 + 0.8 * pow(inside / Double(n - 1), 1.6)) * smooth(-0.4, 0.3, u) }
            }
            curve[k * 4] = Float(n > 0 ? catmullRom(filled, inside) : centre)
            curve[k * 4 + 1] = Float(centre)
            curve[k * 4 + 2] = Float(half)
            curve[k * 4 + 3] = Float(bright)
        }
        var dots: [Float] = []
        for i in 0..<n {
            if let y = ys[i] { dots += [Float(xs[i]), Float(y), Float(0.35 + 0.5 * Double(i) / Double(max(n - 1, 1)))] }
        }
        return Nights(curve: curve, dots: dots, xs: xs, ys: ys, x0: x0, x1: x1, centre: centre, half: half)
    }

    // MARK: Trends

    struct Days {
        var curve: [Float]
        var dots: [Float]
        var left: Double
        var right: Double
        var bottom: Double
        var count: Int

        func index(_ x: Double) -> Int {
            guard count > 1 else { return 0 }
            return min(max(Int(((x - left) / (right - left) * Double(count - 1)).rounded()), 0), count - 1)
        }

        func x(_ i: Int) -> Double { count > 1 ? left + (right - left) * Double(i) / Double(count - 1) : right }
    }

    /// Missing days take the nearest earlier value, the first ones the nearest later; nil when nothing is there.
    static func filled(_ v: [Double?]) -> [Double]? {
        guard let first = v.first(where: { $0 != nil }) ?? nil else { return nil }
        var last = first
        return v.map { x in
            if let x { last = x }
            return last
        }
    }

    /// A period of days: the 7-day average as the trail, the usual range as the band, nights as faint dots.
    static func days(size: CGSize, points: [TrendsPage.Point], dotted: Bool) -> Days {
        let w = Double(size.width), h = Double(size.height), n = points.count
        let left = -6.0, right = max(w - 84, 60), top = 108.0, bottom = max((h * 0.46).rounded(), top + 60)
        var lo = Double.infinity, hi = -Double.infinity
        for p in points {
            for v in [p.mean, p.low, p.high, dotted ? p.value : nil] {
                if let v, v.isFinite { lo = min(lo, v); hi = max(hi, v) }
            }
        }
        if !(lo < hi) {
            let mid = lo.isFinite ? lo : 0
            lo = mid - 1; hi = mid + 1
        }
        let pad = (hi - lo) * 0.06
        lo -= pad; hi += pad
        let scale = (bottom - top) / (hi - lo), mid = (top + bottom) / 2
        func y(_ v: Double) -> Double { bottom - (v - lo) * scale }
        let means = filled(points.map(\.mean)), lows = filled(points.map(\.low)), highs = filled(points.map(\.high))
        var curve = [Float](repeating: 0, count: samples * 4)
        for k in 0..<samples {
            let x = w * Double(k) / Double(samples - 1)
            let raw = n > 1 ? (x - left) / (right - left) * Double(n - 1) : 0
            let u = min(max(raw, 0), Double(max(n - 1, 0)))
            let i = min(Int(u.rounded(.down)), max(n - 1, 0)), j = min(i + 1, max(n - 1, 0)), f = u - Double(i)
            func at(_ a: [Double]?) -> Double? { a.map { $0[i] + ($0[j] - $0[i]) * f } }
            let line = n > 0 ? (at(means).map(y) ?? mid) : mid
            var centre = line, half = 1.5
            if n > 0, let l = at(lows), let g = at(highs) {
                centre = y((l + g) / 2)
                half = max((g - l) / 2 * scale, 1.5)
            }
            let lit = n > 1 && raw <= Double(n - 1) * 1.004 && points[i].mean != nil && points[j].mean != nil
            curve[k * 4] = Float(line)
            curve[k * 4 + 1] = Float(centre)
            curve[k * 4 + 2] = Float(half)
            curve[k * 4 + 3] = Float(lit ? 0.5 + 0.5 * u / Double(n - 1) : 0)
        }
        func soften(_ channel: Int, passes: Int, litOnly: Bool = false) {
            for _ in 0..<passes {
                var previous = curve[channel]
                for k in 1..<(samples - 1) {
                    let v = curve[k * 4 + channel]
                    if !litOnly || curve[k * 4 + 7] > 0 { curve[k * 4 + channel] = (previous + 2 * v + curve[k * 4 + 4 + channel]) / 4 }
                    previous = v
                }
            }
        }
        if n > 90 { soften(0, passes: 2, litOnly: true) }
        soften(1, passes: 4)
        soften(2, passes: 4)
        var dots: [Float] = []
        if dotted, n > 1, n <= samples {
            for i in 0..<n {
                if let v = points[i].value, v.isFinite { dots += [Float(left + (right - left) * Double(i) / Double(n - 1)), Float(y(v)), 0.24] }
            }
        }
        return Days(curve: curve, dots: dots, left: left, right: right, bottom: bottom, count: n)
    }
}

/// The moving parts of a scene, stepped once a frame: the curve easing to its target, the lens on its spring, the
/// light's colour following where the lens sits. A reference the view keeps; nothing here redraws the view.
@MainActor
final class SceneMotion {
    struct Frame {
        var time = 0.0, reveal = 1.0, bloom = 1.0, water = 0.0, stretch = 0.0, dotTop = 0.0, dotBottom = 0.0
        var x = 0.0, y = 0.0, radius = 44.0, press = 0.0
        var tint = SIMD3<Double>(0.34, 0.88, 0.60)
        var curve: [Float] = []
        var dots: [Float] = [0, 0, 0]
    }

    static let usual = SIMD3<Double>(0.34, 0.88, 0.60), above = SIMD3<Double>(0.99, 0.72, 0.36), below = SIMD3<Double>(0.44, 0.63, 1.0)

    private var last: Date?
    private var time = 0.0
    private var curve: [Float] = []
    private var dots: [Float] = []
    private var x = 0.0, velocity = 0.0, press = 0.0, pressVelocity = 0.0, stretch = 0.0
    private var reveal = 1.0, revealTime = 1.5
    private var tint = SceneMotion.usual
    private var appeared: Int?
    private var step = 0.0
    private var turned: Double?

    func frame(now: Date, size: CGSize, target: [Float], targetDots: [Float], restX: Double, dragX: Double?, pressed: Bool,
               follow: Bool, rideFrom: Double?, appear: Int, breaths: Double, still: Bool) -> Frame {
        let dt = last.map { min(max(now.timeIntervalSince($0), 0) / ScreenshotMode.slow, 0.05) } ?? 0
        last = now
        step = still ? 1 : dt
        let width = Double(size.width)
        if appeared != appear || curve.count != target.count {
            // Drawn in again: Today's trail from the left with the lens riding it, a period unfurling from a flat line.
            let first = appeared == nil
            appeared = appear
            curve = target
            if rideFrom == nil, !still, target.count >= 8 {
                let mid = target[1 + (target.count / 8) * 4]
                for k in stride(from: 0, to: curve.count, by: 4) { curve[k] = mid; curve[k + 1] = mid; curve[k + 2] = 1.5; curve[k + 3] = 0 }
            }
            reveal = still || rideFrom == nil ? 1 : 0
            revealTime = first ? 1.5 : 0.8
            x = still ? restX : (rideFrom ?? restX)
            velocity = 0
            dots = targetDots
            for k in stride(from: 2, to: dots.count, by: 3) where !still { dots[k] = 0 }
        }
        if !still { time += dt }
        let k = still ? Float(1) : Float(1 - exp(-dt / 0.14))
        for i in curve.indices { curve[i] += (target[i] - curve[i]) * k }
        if dots.count != targetDots.count {
            dots = targetDots
            for i in stride(from: 2, to: dots.count, by: 3) where !still { dots[i] = 0 }
        }
        for i in stride(from: 0, to: dots.count, by: 3) {
            dots[i] = targetDots[i]; dots[i + 1] = targetDots[i + 1]
            dots[i + 2] += (targetDots[i + 2] - dots[i + 2]) * k
        }
        if reveal < 1 { reveal = min(1, reveal + dt / revealTime) }
        if let dragX {
            if dt > 0 { velocity = velocity * 0.5 + (dragX - x) / dt * 0.5 }
            x = dragX
        } else if reveal < 1, let from = rideFrom {
            x = from + (restX - from) * SceneGeometry.easeOut(reveal)
            velocity = 0
        } else if still {
            x = restX; velocity = 0
        } else {
            velocity += (-260 * (x - restX) - 24 * velocity) * dt
            x += velocity * dt
        }
        let y = SceneGeometry.sample(curve, x, width: width, channel: 0)
        let centre = SceneGeometry.sample(curve, x, width: width, channel: 1), half = max(SceneGeometry.sample(curve, x, width: width, channel: 2), 1)
        // The light warms above the usual range and cools under it.
        var want = Self.usual, glow = 1.0
        if follow {
            let z = (centre - y) / half
            let up = SceneGeometry.smooth(0.8, 1.3, z), down = SceneGeometry.smooth(-0.8, -1.3, z)
            want = Self.usual + (Self.above - Self.usual) * up
            want = want + (Self.below - want) * down
            glow = 1 + 0.14 * up - 0.24 * down
        }
        tint += (want - tint) * (still ? 1 : 1 - exp(-dt / 0.22))
        let held = pressed ? 1.0 : 0.0
        if still {
            press = held; stretch = 0
        } else {
            pressVelocity += (-420 * (press - held) - 22 * pressVelocity) * dt
            press += pressVelocity * dt
            stretch += (min(abs(velocity) / 2600, 0.14) - stretch) * (1 - exp(-dt / 0.07))
        }
        var f = Frame()
        f.time = time
        f.reveal = reveal
        // The light breathes at the night's breathing rate.
        f.bloom = glow * (1 + (still ? 0 : 0.06 * sin(time * 2 * .pi * breaths / 60)))
        f.water = centre + half
        f.stretch = stretch
        f.x = x; f.y = y
        f.radius = 44 * (1 + 0.14 * press)
        f.press = press
        f.tint = tint
        f.curve = curve
        f.dots = dots.isEmpty ? [0, 0, 0] : dots
        var top = Double.infinity, bottom = -Double.infinity
        for i in stride(from: 1, to: dots.count, by: 3) { top = min(top, Double(dots[i])); bottom = max(bottom, Double(dots[i])) }
        f.dotTop = top - 6; f.dotBottom = bottom + 6
        return f
    }

    /// A tick under the finger as the lens crosses a night.
    func nudge() { pressVelocity -= 2.4 }

    /// Where the lens's label is: 0 over the lens, 1 under it, eased from one to the other. Once a frame.
    func turn(_ under: Bool) -> Double {
        let want = under ? 1.0 : 0.0
        guard let now = turned else {
            turned = want
            return want
        }
        let next = now + (want - now) * (1 - exp(-step / 0.07))
        let settled = abs(want - next) < 0.01 ? want : next
        turned = settled
        return settled
    }
}

/// The band of light, the trail and the glass lens, drawn by the shader; `overlay` places what follows the lens.
struct HorizonScene<Overlay: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    let size: CGSize
    let curve: [Float]
    let dots: [Float]
    var dotRadius = 3.0
    let restX: Double
    let dragX: Double?
    var follow = false
    /// Today: the trail draws in from here with the lens riding it.
    var rideFrom: Double? = nil
    var appear = 0
    var breaths = 14.5
    let motion: SceneMotion
    @ViewBuilder let overlay: (CGPoint, Double) -> Overlay
    @State private var onScreen = true

    var body: some View {
        // Nothing is drawn while it is scrolled away or the app is not in front; with Reduce Motion only a touch moves it.
        let paused = !onScreen || scenePhase != .active || (reduceMotion && dragX == nil)
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: paused)) { timeline in
            let f = motion.frame(now: timeline.date, size: size, target: curve, targetDots: dots, restX: restX, dragX: dragX,
                                 pressed: dragX != nil, follow: follow, rideFrom: rideFrom, appear: appear, breaths: breaths,
                                 still: reduceMotion)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.night)
                    .colorEffect(ShaderLibrary.olHorizon(
                        .float2(size),
                        .float4(f.time, f.reveal, f.bloom, dotRadius),
                        .float4(f.water, f.stretch, f.dotTop, f.dotBottom),
                        .float4(Double(displayScale), Double(SceneGeometry.samples), 0, 0),
                        .float4(f.x, f.y, f.radius, f.press),
                        .float4(f.tint.x, f.tint.y, f.tint.z, 0),
                        .floatArray(f.curve),
                        .floatArray(f.dots)))
                overlay(CGPoint(x: f.x, y: f.y), f.radius)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
        .onScrollVisibilityChange(threshold: 0.02) { onScreen = $0 }
    }
}

/// The small glass label that rides with the lens.
struct LensTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.label)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// The lens's label in its place: over the lens while there is room for it under the page's title row, under the
/// lens when the lens rides high. `under` is 0 for over, 1 for under; in between it fades from one to the other.
struct LensLabel: View {
    let text: String
    let lens: CGPoint
    let radius: Double
    let width: Double
    let under: Double

    /// Whether a label over a lens centred at `y` would run into the title row that ends at `top`.
    static func crowded(_ y: Double, top: Double) -> Bool { y - 84 < top + 2 }

    var body: some View {
        let x = min(max(Double(lens.x), 64), width - 64), y = Double(lens.y)
        if under < 0.99 { LensTag(text: text).opacity(1 - under).position(x: x, y: y - radius - 26) }
        if under > 0.01 { LensTag(text: text).opacity(under).position(x: x, y: y + radius + 26) }
    }
}

/// How far down a scene the page's title row reaches, in the scene's own points: what floats in the scene keeps
/// under it.
private struct SceneTopKey: EnvironmentKey {
    static let defaultValue = 108.0
}

extension EnvironmentValues {
    var sceneTop: Double {
        get { self[SceneTopKey.self] }
        set { self[SceneTopKey.self] = newValue }
    }
}

/// A hero's words, at its foot: a quiet line, the headline in the serif, a sentence under it.
struct HeroWords<Middle: View>: View {
    let kicker: String
    let headline: String
    let sentence: String?
    var headlineSize: CGFloat = 40
    @ViewBuilder let middle: () -> Middle

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(kicker).scaledFont(15).foregroundStyle(Theme.secondary)
            middle()
            Text(headline)
                .scaledFont(headlineSize, design: .serif)
                .tracking(-0.5)
                .foregroundStyle(Theme.label)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
            if let sentence {
                Text(sentence)
                    .scaledFont(16)
                    .lineSpacing(3)
                    .foregroundStyle(Theme.label.opacity(0.84))
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // The scene keeps its size; its words grow only so far.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .allowsHitTesting(false)
    }
}

extension HeroWords where Middle == EmptyView {
    init(kicker: String, headline: String, sentence: String?, headlineSize: CGFloat = 40) {
        self.init(kicker: kicker, headline: headline, sentence: sentence, headlineSize: headlineSize) { EmptyView() }
    }
}

/// One measure: its name and word, the value, and the line with the usual range and the night's dot on it.
struct MeasureRow: View {
    @EnvironmentObject var model: AppModel
    let measure: Trail.Measure
    var calm = false

    var body: some View {
        let color = Theme.state(measure.side)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(measure.name).scaledFont(17, .semibold).foregroundStyle(Theme.label)
                    HStack(spacing: 7) {
                        StateMark(side: measure.side).fill(color).frame(width: 9, height: 9)
                        Text(measure.word).scaledFont(14).foregroundStyle(color)
                    }
                }
                Spacer(minLength: 8)
                if !calm, let value = measure.value {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(value).scaledFont(40, .light).monospacedDigit().tracking(-1).foregroundStyle(Theme.label)
                            .contentTransition(.numericText())
                        if !measure.unit.isEmpty { Text(measure.unit).scaledFont(14).foregroundStyle(Theme.secondary) }
                    }
                    .lineLimit(1)
                    .fixedSize()
                }
            }
            RangeLine(measure: measure, color: color).frame(height: 40).padding(.top, 14)
        }
        .padding(.top, 16)
        .padding(.bottom, 6)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(measure.spoken(model.lang))
    }
}

/// The row's line: thin all the way, thick over the usual range with its two ends written under it, the night's dot.
struct RangeLine: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let measure: Trail.Measure
    let color: Color

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.track).frame(width: w, height: 2).offset(y: 9)
                if let from = measure.bandFrom, let to = measure.bandTo {
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.usual.opacity(0.95), Theme.usual.opacity(0.62)], startPoint: .top, endPoint: .bottom))
                        .frame(width: max((to - from) * w, 2), height: 7)
                        .shadow(color: Theme.usual.opacity(0.32), radius: 7)
                        .offset(x: from * w, y: 6.5)
                    if let low = measure.low {
                        Text(low).scaledFont(12).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                            .position(x: from * w, y: 30)
                    }
                    if let high = measure.high {
                        Text(high).scaledFont(12).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                            .position(x: to * w, y: 30)
                    }
                }
                if let dot = measure.dot {
                    Circle().fill(.white)
                        .overlay(Circle().stroke(Theme.night, lineWidth: 3))
                        .overlay(Circle().stroke(color, lineWidth: 1.5).padding(-3.5))
                        .frame(width: 12, height: 12)
                        .shadow(color: color.opacity(0.9), radius: 7)
                        .position(x: min(max(dot * w, 8), w - 8), y: 10)
                        .animation(reduceMotion ? nil : Animation.spring(duration: 0.5, bounce: 0.2).filmed, value: dot)
                }
            }
        }
        .chartTextLimit()
        .accessibilityHidden(true)
    }
}

/// A section's title in the serif, with a quiet line under it.
struct SectionTitle: View {
    let title: String
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).scaledFont(27, design: .serif).foregroundStyle(Theme.label)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Text(note).scaledFont(14).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 26)
        .padding(.bottom, 14)
    }
}
