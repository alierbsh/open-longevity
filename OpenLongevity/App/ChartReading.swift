import Accessibility
import Presentation
import SwiftUI
import UIKit

// Reading a chart: touch and hold, then slide along it (the value under the finger shows above the chart, with a
// light tick at each new point, the app's only haptic); and VoiceOver: what the chart shows, the reading in a
// sentence, the points as an audio graph.

/// Touch and hold: the long press of UIKit, so a quick swipe still scrolls the page and a held finger reads the chart.
struct ScrubPress: UIGestureRecognizerRepresentable {
    let changed: (CGPoint?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let r = UILongPressGestureRecognizer()
        r.minimumPressDuration = 0.25
        return r
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: changed(context.converter.localLocation)
        default: changed(nil)
        }
    }
}

struct Scrubbing: ViewModifier {
    let count: Int
    /// Where point `i` sits across a chart this wide; nil: it has nothing to read.
    let x: (Int, CGFloat) -> CGFloat?
    let tip: (Int) -> String?
    @State private var index: Int?
    @State private var width: CGFloat = 0
    @State private var bubble: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .topLeading) {
                if let i = index, let text = tip(i), let px = x(i, width) {
                    GeometryReader { g in
                        Rectangle().fill(Color.white.opacity(0.5))
                            .frame(width: 1, height: g.size.height)
                            .offset(x: px - 0.5)
                        Text(text)
                            .scaledFont(12, .bold)
                            .monospacedDigit()
                            .foregroundStyle(Theme.label)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0x2A2E3B), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            .fixedSize()
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bubble = $0 }
                            .offset(x: min(max(px - bubble / 2, 0), max(g.size.width - bubble, 0)), y: -34)
                    }
                    .allowsHitTesting(false)
                }
            }
            .gesture(ScrubPress { point in
                index = point.flatMap { nearest($0.x) }
            })
            .sensoryFeedback(.selection, trigger: index) { _, new in new != nil }
    }

    /// The readable point nearest the finger.
    func nearest(_ px: CGFloat) -> Int? {
        var best: Int?, gap = CGFloat.infinity
        for i in 0..<count {
            guard tip(i) != nil, let p = x(i, width) else { continue }
            if abs(p - px) < gap {
                gap = abs(p - px)
                best = i
            }
        }
        return best
    }
}

/// A chart for VoiceOver's audio graph: each point's reading and value.
struct ChartAX: AXChartDescriptorRepresentable {
    let title: String
    let summary: String?
    let points: [(String, Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        // Categories must differ: a repeated reading gets its place added.
        var seen = Set<String>()
        let named = points.enumerated().map { k, p -> (String, Double) in
            var name = p.0
            if seen.contains(name) { name += " (\(k + 1))" }
            seen.insert(name)
            return (name, p.1)
        }
        let values = named.map(\.1)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let range = lo < hi ? lo...hi : (lo - 1)...(hi + 1)
        let x = AXCategoricalDataAxisDescriptor(title: title, categoryOrder: named.map(\.0))
        let y = AXNumericDataAxisDescriptor(title: title, range: range, gridlinePositions: []) { _ in "" }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true, dataPoints: named.map { AXDataPoint(x: $0.0, y: $0.1) })
        return AXChartDescriptor(title: title, summary: summary, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

struct ChartAccessibility: ViewModifier {
    let title: String
    let summary: String?
    let points: [(String, Double)]

    func body(content: Content) -> some View {
        let labelled = content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(summary ?? "")
        if points.isEmpty {
            labelled
        } else {
            labelled.accessibilityChartDescriptor(ChartAX(title: title, summary: summary, points: points))
        }
    }
}

extension View {
    /// Touch and hold to read point `i` of `count`; `x` places it across the chart's width.
    func scrubbing(count: Int, x: @escaping (Int, CGFloat) -> CGFloat?, tip: @escaping (Int) -> String?) -> some View {
        modifier(Scrubbing(count: count, x: x, tip: tip))
    }

    /// A chart as one VoiceOver element: what it shows, the reading in a sentence, its points as an audio graph.
    func chartAccessibility(_ title: String, _ summary: String?, points: [(String, Double)] = []) -> some View {
        modifier(ChartAccessibility(title: title, summary: summary, points: points))
    }
}

extension Details.Series {
    func tip(_ i: Int) -> String? {
        guard let tips, i >= 0, i < tips.count else { return nil }
        return tips[i]
    }

    /// The points VoiceOver's audio graph plays: each reading with its height.
    var spokenPoints: [(String, Double)] {
        points.indices.compactMap { i in
            guard let v = points[i], let t = tip(i) else { return nil }
            return (t, v)
        }
    }
}
