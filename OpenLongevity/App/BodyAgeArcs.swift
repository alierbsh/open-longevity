import Presentation
import SwiftUI

/// The Body Age picture: the person's years as arcs around one centre, like growth rings. Decades are a little
/// brighter and written under the baseline; the last whole year is the dashed arc; Body Age is the bright arc, its
/// range the glowing band, with the white dot on it. It grows out of the centre when it appears, then light keeps
/// travelling outward through the years while the arcs breathe. With Reduce Motion it is drawn once and stays still.
struct BodyAgeArcs: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let rings: HealthspanPage.Rings
    /// When it came on screen: the drawing-in is timed from here.
    @State private var appeared = Date()
    @State private var onScreen = true

    /// The picture's proportions: a half disc, the room over it for the glow, the ages under it.
    static let shape = CGSize(width: 338, height: 197)

    var body: some View {
        picture
            .aspectRatio(Self.shape, contentMode: .fit)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
            .onAppear { appeared = Date() }
            // Nothing is drawn while it is scrolled away or the app is not in front.
            .onScrollVisibilityChange(threshold: 0.05) { onScreen = $0 }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var picture: some View {
        if reduceMotion {
            Canvas { context, size in
                ArcsDrawing(rings: rings, size: size, time: nil).draw(in: &context)
            }
        } else {
            // Low Power Mode: half the frames.
            let interval: Double = ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 15.0 : 1.0 / 30.0
            TimelineView(.animation(minimumInterval: interval, paused: !onScreen || scenePhase != .active)) { timeline in
                // A clock set back must not leave the picture waiting to begin.
                let time: Double = abs(timeline.date.timeIntervalSince(appeared))
                Canvas { context, size in
                    ArcsDrawing(rings: rings, size: size, time: time).draw(in: &context)
                }
            }
        }
    }
}

/// One frame of the picture. `time` is the seconds since it appeared; nil draws it finished and still.
private struct ArcsDrawing {
    let rings: HealthspanPage.Rings
    let size: CGSize
    let time: Double?
    /// The middle of the baseline, and the outer radius in points.
    let centre: CGPoint
    let reach: CGFloat

    /// Straight pieces per arc.
    static let segments: Int = 72
    /// How far an arc strays from a circle, as a share of its radius: years are not drawn with a compass.
    static let irregularity: Double = 0.022
    /// A wave of light leaves the centre this often (seconds), takes this long to cross, and the first one leaves
    /// this long after the picture appears.
    static let wavePeriod: Double = 6.5
    static let waveTravel: Double = 3.2
    static let waveFirst: Double = 2.0
    /// How far past Body Age's arc a wave runs before it fades, as a share of the outer radius.
    static let waveOverrun: Double = 0.14

    init(rings: HealthspanPage.Rings, size: CGSize, time: Double?) {
        self.rings = rings
        self.size = size
        self.time = time
        let baseline: CGFloat = size.height - 24
        centre = CGPoint(x: size.width / 2, y: baseline)
        reach = max(min(size.width / 2 - 10, baseline - 14), 1)
    }

    // MARK: time

    static func unit(_ x: Double) -> Double { min(max(x, 0), 1) }

    static func easeOut(_ x: Double) -> Double {
        let u: Double = 1 - unit(x)
        return 1 - u * u * u
    }

    /// Past its end and back: the dot landing.
    static func easeBack(_ x: Double) -> Double {
        let u: Double = unit(x) - 1
        let c: Double = 1.70158
        return 1 + (c + 1) * u * u * u + c * u * u
    }

    var clock: Double { time ?? 0 }

    /// Share of the years drawn so far.
    var grown: Double {
        guard let time else { return 1 }
        return Self.easeOut(time / 1.3)
    }

    /// How far the band and the dot have come in.
    var arrived: Double {
        guard let time else { return 1 }
        return Self.unit((time - 1.15) / 0.55)
    }

    /// Years (and parts of a year) drawn so far.
    var shown: Double { grown * Double(rings.age) }

    /// Seconds into the current wave of light; nil before the first one and when still.
    var wave: Double? {
        guard let time, time > Self.waveFirst else { return nil }
        return (time - Self.waveFirst).truncatingRemainder(dividingBy: Self.wavePeriod)
    }

    /// Where Body Age's arc is (the person's own while there is no number), as a share of the outer radius.
    var target: Double { rings.radius(rings.body ?? Double(rings.age)) }

    /// How much a wave lifts the arc at `rho`.
    func lift(_ rho: Double) -> Double {
        guard let wave else { return 0 }
        let front: Double = wave / Self.waveTravel * (target + Self.waveOverrun)
        let d: Double = (rho - front) / 0.075
        return 0.5 * exp(-d * d)
    }

    /// 1 at the moment a wave reaches Body Age's arc.
    var arrival: Double {
        guard let wave else { return 0 }
        let at: Double = Self.waveTravel * target / (target + Self.waveOverrun)
        let d: Double = (wave - at) / 0.45
        return exp(-d * d)
    }

    // MARK: shape

    /// The slow unevenness of the arcs. `phi` runs from 0 at the left end, over the top, to π at the right end.
    func field(_ rho: Double, _ phi: Double) -> Double {
        let t: Double = clock
        let a: Double = 0.55 * sin(2 * phi + 1.3 + 2.2 * rho + 0.45 * t)
        let b: Double = 0.30 * sin(3 * phi + 4.1 - 3.1 * rho - 0.31 * t)
        let c: Double = 0.15 * sin(5 * phi + 0.7 + 4.0 * rho + 0.23 * t)
        return a + b + c
    }

    /// A point of the arc at `rho` (a share of the outer radius). Both ends stay on the baseline's ages.
    func point(_ rho: Double, _ phi: Double) -> CGPoint {
        let stray: Double = 1 + Self.irregularity * sin(phi) * field(rho, phi)
        let r: CGFloat = reach * CGFloat(rho * stray)
        return CGPoint(x: centre.x - r * CGFloat(cos(phi)), y: centre.y - r * CGFloat(sin(phi)))
    }

    func arc(_ rho: Double) -> [CGPoint] {
        var points: [CGPoint] = []
        points.reserveCapacity(Self.segments + 1)
        for i in 0...Self.segments {
            points.append(point(rho, Double.pi * Double(i) / Double(Self.segments)))
        }
        return points
    }

    func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    /// Light lying across the arcs, turning slowly: the mask the years are drawn through.
    var sheen: Gradient {
        let turn: Double = 0.9 + 2 * Double.pi * clock / 80
        var stops: [Gradient.Stop] = []
        for i in 0...16 {
            let angle: Double = 2 * Double.pi * Double(i) / 16
            let brightness: Double = 0.74 + 0.26 * cos(2 * (angle - turn))
            stops.append(Gradient.Stop(color: Color.white.opacity(brightness), location: CGFloat(i) / 16))
        }
        return Gradient(stops: stops)
    }

    // MARK: drawing

    func draw(in context: inout GraphicsContext) {
        // Nothing glows below the baseline.
        var above = context
        above.clip(to: Path(CGRect(x: -20, y: -20, width: size.width + 40, height: centre.y + 20)))
        light(in: &above)
        years(in: &above)
        if rings.body != nil, arrived > 0 { band(in: &above) }
        ownYear(in: &above)
        axis(in: &context)
        if rings.body != nil, arrived > 0 { dot(in: &context) }
    }

    /// Light from under the horizon.
    func light(in context: inout GraphicsContext) {
        let r: CGFloat = reach * 1.1
        let glow = Gradient(stops: [
            Gradient.Stop(color: Theme.purple.opacity(0.30 * grown), location: 0),
            Gradient.Stop(color: Theme.purple.opacity(0.11 * grown), location: 0.55),
            Gradient.Stop(color: Theme.purple.opacity(0), location: 1),
        ])
        let disc = Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))
        context.fill(disc, with: .radialGradient(glow, center: centre, startRadius: 0, endRadius: r))
    }

    /// An arc for every whole year before the person's own: decades brighter, the crowded first years quiet, light
    /// lying across them and waves passing through.
    func years(in context: inout GraphicsContext) {
        guard rings.age > 1 else { return }
        var lit = context
        let whole = Path(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        let mask: Gradient = sheen
        let middle: CGPoint = centre
        lit.clipToLayer { layer in
            layer.fill(whole, with: .conicGradient(mask, center: middle, angle: .zero))
        }
        for year in 1..<rings.age {
            let y = Double(year)
            if y > shown + 1 { break }
            let rho: Double = rings.radius(y)
            // Points to the next arc: under about two, the years would run together.
            let room: Double = (rings.radius(y + 1) - rho) * Double(reach)
            let fade: Double = Self.unit(shown + 1 - y) * Self.unit((room - 0.7) / 1.3)
            if fade <= 0 { continue }
            let decade: Bool = year % 10 == 0
            let base: Double = decade ? 0.50 : 0.21
            let alpha: Double = min((base + lift(rho)) * fade, 1)
            lit.stroke(line(arc(rho)), with: .color(Theme.purpleLight.opacity(alpha)), lineWidth: decade ? 1.0 : 0.6)
        }
    }

    /// Body Age: its range as a band with a glow under it, the estimate as the bright arc.
    func band(in context: inout GraphicsContext) {
        guard let body = rings.body else { return }
        let tint: Color = rings.favorable ? Theme.purple : Theme.attention
        let bright: Color = rings.favorable ? Theme.purpleLight : Theme.attentionText
        let outerEdge: [CGPoint] = arc(rings.radius(rings.high ?? body))
        let innerEdge: [CGPoint] = arc(rings.radius(rings.low ?? body))
        var area = Path()
        area.addLines(outerEdge + Array(innerEdge.reversed()))
        area.closeSubpath()
        let estimate: Path = line(arc(rings.radius(body)))
        let breath: Double = time == nil ? 0.5 : 0.5 + 0.5 * sin(2 * Double.pi * clock / 5)
        let glowing: Double = min((0.55 + 0.18 * breath + 0.40 * arrival) * arrived, 1)
        var glow = context
        glow.blendMode = .plusLighter
        glow.addFilter(.blur(radius: 7))
        glow.fill(area, with: .color(tint.opacity(glowing)))
        glow.stroke(estimate, with: .color(bright.opacity(0.9 * arrived)), lineWidth: 4)
        context.fill(area, with: .color(tint.opacity((0.30 + 0.10 * arrival) * arrived)))
        context.stroke(estimate, with: .color(bright.opacity(arrived)), lineWidth: 2)
    }

    /// The person's own age: the last whole year, dashed.
    func ownYear(in context: inout GraphicsContext) {
        let alpha: Double = Self.unit(shown - Double(rings.age) + 1.5)
        guard alpha > 0 else { return }
        let style = StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [2.5, 3.5])
        let own: Path = line(arc(rings.radius(Double(rings.age))))
        context.stroke(own, with: .color(Theme.label.opacity(0.8 * alpha)), style: style)
    }

    /// The baseline is an axis of years, written both ways from the middle.
    func axis(in context: inout GraphicsContext) {
        var base = Path()
        base.move(to: CGPoint(x: centre.x - reach - 6, y: centre.y + 0.5))
        base.addLine(to: CGPoint(x: centre.x + reach + 6, y: centre.y + 0.5))
        context.stroke(base, with: .color(Color.white.opacity(0.10)), lineWidth: 1)
        for tick in rings.ticks where Double(tick.years) <= shown + 0.5 {
            let r: CGFloat = reach * CGFloat(rings.radius(Double(tick.years)))
            let weight: Font.Weight = tick.own ? .heavy : .semibold
            let colour: Color = tick.own ? Theme.label : Theme.secondary
            let label: Text = Text(verbatim: String(tick.years))
                .font(.system(size: 10, weight: weight))
                .monospacedDigit()
                .foregroundStyle(colour)
            context.draw(label, at: CGPoint(x: centre.x - r, y: centre.y + 6), anchor: .top)
            context.draw(label, at: CGPoint(x: centre.x + r, y: centre.y + 6), anchor: .top)
        }
    }

    /// The white dot on Body Age's arc, at the top.
    func dot(in context: inout GraphicsContext) {
        guard let body = rings.body else { return }
        let p: CGPoint = point(rings.radius(body), Double.pi / 2)
        let r: CGFloat = 5.2 * CGFloat(Self.easeBack(arrived))
        guard r > 0 else { return }
        let disc = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        var bright = context
        bright.addFilter(.shadow(color: Color.white.opacity(0.75 * arrived), radius: 7))
        bright.fill(disc, with: .color(Color.white.opacity(arrived)))
    }
}

/// What the arcs are: the bright one, the dashed one, the thin ones.
struct BodyAgeLegend: View {
    let rings: HealthspanPage.Rings

    var body: some View {
        // Side by side while they fit; under each other at the largest text sizes.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var entries: some View {
        if rings.legend.count == 3 {
            if rings.body != nil {
                entry(rings.legend[0]) {
                    Capsule().fill(rings.favorable ? Theme.purpleLight : Theme.attentionText).frame(width: 14, height: 3)
                }
            }
            entry(rings.legend[1]) {
                HorizontalLine()
                    .stroke(Theme.label.opacity(0.8), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2.5, 3.5]))
                    .frame(width: 16, height: 2)
            }
            entry(rings.legend[2]) {
                Capsule().fill(Theme.purpleLight.opacity(0.6)).frame(width: 14, height: 1)
            }
        }
    }

    private func entry<Mark: View>(_ text: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(text).scaledFont(11, .semibold).foregroundStyle(Theme.secondary).lineLimit(1).fixedSize()
        }
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
