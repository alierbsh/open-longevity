import Presentation
import SwiftUI

/// The scene at the top of Healthspan: one arc for each year lived, the person's age dashed, Body Age the bright
/// arc with its range as a haze. The glass magnifies the place where the two meet, eight times, so a tenth of a
/// year can be told apart. Leaving a contribution out moves the bright arc to where it would stand without it.
struct RingsHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var model: AppModel
    let page: HealthspanPage
    let rings: HealthspanPage.Rings
    /// The contributions left out, by name.
    let off: Set<String>
    let size: CGSize
    @State private var motion = RingsMotion()
    @State private var onScreen = true

    var body: some View {
        let tr = model.tr
        let left = page.contributions.filter { off.contains($0.name) && $0.years != nil }
        // Years in the person's favour make Body Age younger: without them it is that much older.
        let shift = left.reduce(0.0) { $0 + ($1.years ?? 0) }
        let target = rings.body.map { min(max($0 + shift, 1), rings.outer) }
        let w = Double(size.width), h = Double(size.height)
        let cx = w / 2, cy = h - 312
        // Room above the arcs for the glass and, over it, the tab's name.
        let radius = max(min(w / 2 - 24, cy - 128), 40)
        let paused = !onScreen || scenePhase != .active || (reduceMotion && motion.settled(target))
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: paused)) { timeline in
            let f = motion.frame(now: timeline.date, target: target, still: reduceMotion)
            let outer = radius * f.grow
            let value = f.body ?? Double(rings.age)
            let lx = cx, ly = cy - outer * rings.radius(value)
            // The range moves with the arc when a contribution is left out.
            let moved = (f.body ?? 0) - (rings.body ?? 0)
            let low = (rings.low ?? value) + moved, high = (rings.high ?? value) + moved
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.night)
                    .colorEffect(ShaderLibrary.olRings(
                        .float2(size),
                        .float4(f.time, 1 + (reduceMotion ? 0 : 0.05 * sin(f.time * 1.5)), Double(displayScale), f.body == nil ? 0 : 1),
                        .float4(cx, cy, outer, rings.outer),
                        .float4(value, Double(rings.age), low, high),
                        .float4(lx, ly, f.body == nil ? 0 : 44, 0),
                        .float4(SceneMotion.usual.x, SceneMotion.usual.y, SceneMotion.usual.z, HealthspanPage.Rings.exponent)))
                // The ages under the baseline.
                ForEach(rings.ticks, id: \.years) { tick in
                    let r = outer * rings.radius(Double(tick.years))
                    ForEach([-1.0, 1.0], id: \.self) { side in
                        Text("\(tick.years)").font(.system(size: 12, weight: tick.own ? .semibold : .regular)).monospacedDigit()
                            .foregroundStyle(tick.own ? Theme.label : Theme.label.opacity(0.6)).fixedSize()
                            .position(x: cx + side * r, y: cy + 18)
                    }
                }
                if f.body != nil {
                    // Which line in the glass is which.
                    HStack(spacing: 6) {
                        Text(rings.legend.count > 1 ? rings.legend[1] : "")
                        HairStroke().stroke(Theme.label, style: StrokeStyle(lineWidth: 2, dash: [3, 3])).frame(width: 16, height: 2)
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.label).fixedSize()
                    .frame(width: 140, alignment: .trailing)
                    .position(x: lx - 124, y: ly)
                    HStack(spacing: 6) {
                        HairStroke().stroke(Theme.usual, lineWidth: 2).frame(width: 16, height: 2)
                        Text(HealthspanPage.bodyAge)
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.label).fixedSize()
                    .frame(width: 140, alignment: .leading)
                    .position(x: lx + 124, y: ly)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .accessibilityHidden(true)
            .overlay(alignment: .bottom) { words(shown: f.body, left: left, tr: tr) }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .onScrollVisibilityChange(threshold: 0.02) { onScreen = $0 }
        #if DEBUG
        // The workflow's film (`-OLDemo 1`): the arcs grow out of the centre again, every five seconds of its slowed time.
        .task {
            guard ScreenshotMode.demo else { return }
            try? await Task.sleep(for: .seconds(10))
            while !Task.isCancelled {
                motion = RingsMotion()
                try? await Task.sleep(for: .seconds(5 * ScreenshotMode.slow))
            }
        }
        #endif
    }

    @ViewBuilder private func words(shown: Double?, left: [HealthspanPage.Contribution], tr: Bool) -> some View {
        if let shown {
            let kicker = left.isEmpty ? HealthspanPage.bodyAge
                : (left.count == 1 ? (tr ? "\(left[0].name) sayılmadan" : "Without \(left[0].name.lowercased())")
                                   : (tr ? "\(left.count) etken sayılmadan" : "Without \(left.count) inputs"))
            let note = [left.isEmpty ? page.range?.capitalizedFirst(model.lang).appending(".") : nil, page.ageNote].compactMap { $0 }.joined(separator: " ")
            HeroWords(kicker: kicker, headline: Self.stand(shown, age: rings.age, tr: tr), sentence: note.isEmpty ? nil : note, headlineSize: 32) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.number(shown, decimals: 1, model.lang)).font(.system(size: 64, weight: .thin)).monospacedDigit().tracking(-2)
                        .foregroundStyle(Theme.label)
                    Text(left.isEmpty ? (page.difference ?? "") : (rings.legend.count > 1 ? rings.legend[1] : ""))
                        .font(.system(size: 15)).foregroundStyle(Theme.secondary)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                .padding(.top, 2)
            }
        } else {
            // No number yet: the years alone, and what it is waiting for.
            HeroWords(kicker: HealthspanPage.bodyAge, headline: page.sentence, sentence: nil, headlineSize: 24)
        }
    }

    /// Where Body Age stands beside the person's age, in a few words.
    static func stand(_ body: Double, age: Int, tr: Bool) -> String {
        HealthspanPage.stand(body, age: age, tr ? .tr : .en)
    }
}

/// A short horizontal stroke: the legend's dashed and solid marks.
private struct HairStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// The arcs growing out of the centre when they appear, and Body Age on a spring towards where it should stand.
@MainActor
final class RingsMotion {
    struct Frame {
        var time = 0.0, grow = 1.0
        var body: Double?
    }

    private var last: Date?
    private var time = 0.0, grown = 0.0, velocity = 0.0
    private var body: Double?

    func settled(_ target: Double?) -> Bool { last != nil && body == target }

    func frame(now: Date, target: Double?, still: Bool) -> Frame {
        let dt = last.map { min(max(now.timeIntervalSince($0), 0) / ScreenshotMode.slow, 0.05) } ?? 0
        last = now
        if !still { time += dt; grown += dt }
        if let target {
            if let b = body, !still {
                velocity += (-150 * (b - target) - 17 * velocity) * dt
                body = b + velocity * dt
                if abs(b - target) < 0.0005, abs(velocity) < 0.001 { body = target; velocity = 0 }
            } else {
                body = target; velocity = 0
            }
        } else {
            body = nil
        }
        return Frame(time: time, grow: still ? 1 : 0.55 + 0.45 * SceneGeometry.easeOut(grown / 1.5), body: body)
    }
}
