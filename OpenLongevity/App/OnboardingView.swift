import Presentation
import SwiftUI

/// The first run (design B_Onb1–5): welcome, how it reads, the four parts, Health permission, reading the history.
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var page = 0
    @State private var asking = false

    var text: Onboarding { Onboarding(model.lang) }
    static let pages = 5

    var body: some View {
        ZStack {
            OnboardingBackground()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    Group {
                        switch page {
                        case 0: WelcomePage(text: text)
                        case 1: HowPage(text: text)
                        case 2: PartsPage(text: text)
                        case 3: PermissionPage(text: text)
                        default: PreparationPage(text: text)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.bottom, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                PageDots(count: Self.pages, current: page).padding(.bottom, 22)
                buttons
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .preferredColorScheme(.dark)
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            // Swipe between the first four pages; the last one waits for the history.
            if g.translation.width < -60, page < 3 { go(page + 1) }
            if g.translation.width > 60, page > 0, page < 4 { go(page - 1) }
        })
    }

    func go(_ p: Int) {
        withAnimation(.easeInOut(duration: 0.3)) { page = p }
    }

    @ViewBuilder var buttons: some View {
        switch page {
        case 0:
            PrimaryButton(title: text.start) { go(1) }
        case 1, 2:
            PrimaryButton(title: text.next) { go(page + 1) }
        case 3:
            VStack(spacing: 14) {
                PrimaryButton(title: text.connect, busy: asking) {
                    Task {
                        asking = true
                        let granted = await model.authorizeHealth()
                        asking = false
                        if granted {
                            go(4)
                            await model.useHealth()
                        }
                    }
                }
                Button(text.skip) { model.finishOnboarding() }
                    .scaledFont(15, .semibold)
                    .foregroundStyle(Theme.secondary)
                if case .failed(let message) = model.status {
                    Text(message).font(.footnote).foregroundStyle(Theme.attentionText).multilineTextAlignment(.center)
                }
            }
        default:
            if case .failed = model.status {
                PrimaryButton(title: text.tryAgain) { Task { await model.useHealth() } }
            } else {
                PrimaryButton(title: text.toToday, enabled: model.board != nil && model.status == .idle) {
                    model.finishOnboarding()
                }
            }
        }
    }
}

// MARK: - Pieces

struct OnboardingBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom], startPoint: .top, endPoint: .center)
            RadialGradient(colors: [Theme.accent.opacity(0.2), Theme.accent.opacity(0)], center: UnitPoint(x: 0.5, y: 0.18),
                           startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

struct PrimaryButton: View {
    let title: String
    var enabled = true
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(.white) }
            }
            .scaledFont(17, .bold)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Theme.accent.opacity(enabled ? 1 : 0.35), in: Capsule())
            .shadow(color: Theme.accent.opacity(enabled ? 0.35 : 0), radius: 12, y: 8)
        }
        .disabled(!enabled || busy)
    }
}

struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Theme.accentLight : Color(hex: 0x3A3F4E))
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: current)
    }
}

struct PageTitle: View {
    let caption: String
    let title: String
    var lead: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(text: caption)
            Text(title)
                .scaledFont(30, .heavy)
                .tracking(-0.5)
                .foregroundStyle(Theme.label)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            if let lead {
                Text(lead)
                    .scaledFont(16)
                    .foregroundStyle(Theme.soft)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24)
    }
}

/// A card with a soft glow from one corner.
struct GlowCard<Content: View>: View {
    let glow: Color
    var center: UnitPoint = .topLeading
    var strength = 0.22
    let content: Content

    init(glow: Color, center: UnitPoint = .topLeading, strength: Double = 0.22, @ViewBuilder _ content: () -> Content) {
        self.glow = glow
        self.center = center
        self.strength = strength
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.card)
                    .overlay(RadialGradient(colors: [glow.opacity(strength), glow.opacity(0)], center: center, startRadius: 0, endRadius: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
            }
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

extension Onboarding.Part {
    /// These pages are still in the earlier look, where each part had a colour of its own; the app itself now draws
    /// its charts in one pale tone.
    var color: Color {
        switch self {
        case .recovery: return Theme.accent
        case .sleep: return Color(hex: 0x16AFC5)
        case .load: return Color(hex: 0x3D7BFF)
        case .healthspan: return Theme.healthspan
        }
    }
}

// MARK: - 1 · welcome

struct WelcomePage: View {
    let text: Onboarding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BandPicture().frame(height: 250).padding(.top, 40).padding(.horizontal, -4)
            Text("Open Longevity")
                .scaledFont(40, .heavy)
                .tracking(-1)
                .foregroundStyle(Theme.label)
                .padding(.top, 40)
            Text(text.welcomeLead)
                .scaledFont(18)
                .foregroundStyle(Theme.soft)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(text.pills, id: \.self) { Pill(text: $0) }
            }
            .padding(.top, 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Pill: View {
    let text: String
    var dot: Color?
    var hollow = false

    var body: some View {
        HStack(spacing: 6) {
            if let dot {
                Circle()
                    .fill(hollow ? Color.clear : dot)
                    .overlay(Circle().stroke(hollow ? Theme.secondary : Color.clear, lineWidth: 1.5))
                    .frame(width: 8, height: 8)
            }
            Text(text)
        }
        .scaledFont(13, .bold)
        .foregroundStyle(hollow ? Theme.secondary : Theme.label)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

/// A green band with a bright line running inside it: the person's own range.
struct BandPicture: View {
    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 358, sy = size.height / 250
            for y in [62.0, 124, 186] {
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y * sy))
                grid.addLine(to: CGPoint(x: size.width, y: y * sy))
                ctx.stroke(grid, with: .color(.white.opacity(0.05)), lineWidth: 1)
            }
            var up: [CGPoint] = [], lo: [CGPoint] = [], mid: [CGPoint] = []
            for x in stride(from: 0.0, through: 358, by: 6) {
                let u = 92 + 16 * sin(x / 58), l = 168 + 14 * sin(x / 71 + 1), half = (l - u) / 2
                up.append(CGPoint(x: x * sx, y: u * sy))
                lo.append(CGPoint(x: x * sx, y: l * sy))
                if x <= 330 { mid.append(CGPoint(x: x * sx, y: ((u + l) / 2 + half * 0.62 * sin(x / 34 + 0.4)) * sy)) }
            }
            // One outline, there along the top and back along the bottom (two addLines calls would start two).
            var band = Path()
            band.addLines(up + Array(lo.reversed()))
            band.closeSubpath()
            ctx.fill(band, with: .color(Theme.accent.opacity(0.2)))
            ctx.stroke(band, with: .color(Theme.accent.opacity(0.55)), lineWidth: 1.5)
            var line = Path()
            line.addLines(mid)
            var glow = ctx
            glow.addFilter(.shadow(color: Theme.accent.opacity(0.9), radius: 8))
            glow.stroke(line, with: .color(Theme.healthspan), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let end = mid.last {
                let dot = Path(ellipseIn: CGRect(x: end.x - 8, y: end.y - 8, width: 16, height: 16))
                var bright = ctx
                bright.addFilter(.shadow(color: .white.opacity(0.9), radius: 12))
                bright.fill(dot, with: .color(.white))
                bright.stroke(dot, with: .color(Theme.backgroundBottom), lineWidth: 3)
            }
        }
        .chartAccessibility(AppModel.shared.tr ? "Örnek grafik" : "Sample chart",
                            AppModel.shared.tr ? "Bir değer günler boyunca kendi aralığının bandı içinde ilerliyor."
                                               : "A value moving through the days inside its own range's band.")
    }
}

// MARK: - 2 · how it reads

struct HowPage: View {
    let text: Onboarding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(caption: text.howCaption, title: text.howTitle)
            GlowCard(glow: Theme.accent, strength: 0) {
                HStack {
                    Caption(text: text.chartCaption)
                    Spacer()
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(Theme.accent.opacity(0.32)).frame(width: 12, height: 8)
                        Text(text.chartLegend).scaledFont(11).foregroundStyle(Theme.secondary)
                    }
                }
                NightsPicture(text: text).frame(height: 200).padding(.top, 10)
            }
            .padding(.top, 24)
            Text(text.howLead)
                .scaledFont(16)
                .foregroundStyle(Theme.soft)
                .padding(.top, 24)
                .fixedSize(horizontal: false, vertical: true)
            Text(Self.lead(text.wordsLead))
            .scaledFont(16)
            .foregroundStyle(Theme.soft)
            .padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The lead with its bold words (Text concatenation is deprecated in iOS 26).
    static func lead(_ runs: [Onboarding.Run]) -> AttributedString {
        runs.reduce(into: AttributedString()) { out, run in
            var part = AttributedString(run.text)
            if run.bold {
                part.inlinePresentationIntent = .stronglyEmphasized
                part.foregroundColor = Theme.label
            }
            out += part
        }
    }
}

/// Thirty nights of an example person against the band of their usual range; this morning inside it.
struct NightsPicture: View {
    let text: Onboarding
    static let values = [0.4, 0.1, -0.3, 0.6, 0.9, 0.2, -0.5, 0.0, 0.7, 0.2, 0.3, -0.2, -0.8, 0.1, 0.5, 1.1, 0.4, -1.6, -1.2, -0.4,
                         0.2, 0.6, 0.3, -0.1, 0.8, 1.3, 0.5, 0.0, -0.2, 0.3]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let x = { (i: Int) in (64 + Double(i) * 258 / 29) / 328 * w }
            let y = { (z: Double) in (10 + (3 - z) / 6 * 180) / 200 * h }
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6).fill(Theme.accent.opacity(0.16))
                    .frame(width: w, height: y(-1) - y(1)).offset(y: y(1))
                Text(text.usual).scaledFont(11, .bold).foregroundStyle(Theme.accentText)
                    .offset(x: 4, y: y(1) + 4)
                Text(text.above).scaledFont(10).foregroundStyle(Theme.secondary).offset(x: 4, y: 4)
                Text(text.below).scaledFont(10).foregroundStyle(Theme.secondary).offset(x: 4, y: h - 16)
                Path { p in
                    p.addLines(Self.values.indices.map { CGPoint(x: x($0), y: y(Self.values[$0])) })
                }
                .stroke(Theme.accentLight.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                ForEach(0..<(Self.values.count - 1), id: \.self) { i in
                    Circle().fill(Theme.healthspan).overlay(Circle().stroke(Theme.card, lineWidth: 2))
                        .frame(width: 7, height: 7)
                        .position(x: x(i), y: y(Self.values[i]))
                }
                let last = Self.values.count - 1
                Circle().fill(.white).overlay(Circle().stroke(Theme.card, lineWidth: 2))
                    .frame(width: 14, height: 14)
                    .shadow(color: .white.opacity(0.9), radius: 8)
                    .position(x: x(last), y: y(Self.values[last]))
                Text(text.thisMorning).scaledFont(11, .heavy).foregroundStyle(Theme.label)
                    .fixedSize()
                    .position(x: x(last) - 30, y: y(Self.values[last]) - 18)
            }
        }
        .chartAccessibility(AppModel.shared.tr ? "Örnek: son geceler" : "Example: the last nights",
                            AppModel.shared.tr ? "Gecelerin değerleri ve bu sabahın değeri, son 28 gecenin aralığıyla birlikte."
                                               : "Each night's value and this morning's, with the range of the last 28 nights.")
    }
}

// MARK: - 3 · the four parts

struct PartsPage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let text: Onboarding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(caption: text.partsCaption, title: text.partsTitle, lead: text.partsLead)
            LazyVGrid(columns: flexibleColumns(2, spacing: 12, typeSize), spacing: 12) {
                part(.recovery, center: UnitPoint(x: 0.5, y: 0.6)) {
                    OnboardingArc().frame(height: 66).padding(.top, 10)
                }
                part(.sleep) {
                    Text("7:05").scaledFont(28, .heavy).monospacedDigit().foregroundStyle(Theme.label).padding(.top, 10)
                    StagesPicture().frame(height: 30).padding(.top, 8)
                }
                part(.load) {
                    ExampleBars(values: [15, 42, 40, 34, 44, 72, 18]).frame(height: 70).padding(.top, 18)
                }
                part(.healthspan) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(text.sampleHealthAge).scaledFont(28, .heavy).monospacedDigit()
                        Text(text.sampleHealthAgeLabel).scaledFont(12, .heavy)
                    }
                    .foregroundStyle(Theme.label)
                    .padding(.top, 10)
                    ExampleAxis().frame(height: 24).padding(.top, 12)
                }
            }
            .padding(.top, 24)
        }
    }

    func part<Content: View>(_ p: Onboarding.Part, center: UnitPoint = UnitPoint(x: 0.2, y: 0.2),
                             @ViewBuilder _ content: () -> Content) -> some View {
        GlowCard(glow: p.color, center: center, strength: p == .healthspan ? 0.16 : 0.22) {
            Caption(text: text.partNames[p] ?? "")
            content()
            Spacer(minLength: 0)
            Text(text.partTexts[p] ?? "")
                .scaledFont(13)
                .foregroundStyle(Theme.soft)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 205, alignment: .top)
    }
}

/// Recovery's arc with an example night just above the middle.
struct OnboardingArc: View {
    var body: some View {
        GeometryReader { g in
            let r = min(g.size.width / 2, g.size.height) - 6
            let c = CGPoint(x: g.size.width / 2, y: g.size.height - 2)
            ZStack {
                ArcShape(from: 180, to: 360, radius: r, center: c)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                ArcShape(from: RecoveryArc.angle(-1), to: RecoveryArc.angle(1), radius: r, center: c)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10))
                    .shadow(color: Theme.accent.opacity(0.8), radius: 6)
                let a = RecoveryArc.angle(0.3) * .pi / 180
                Circle().fill(.white).overlay(Circle().stroke(Theme.card, lineWidth: 2))
                    .frame(width: 12, height: 12)
                    .position(x: c.x + r * cos(a), y: c.y + r * sin(a))
            }
        }
    }
}

/// An example night's stages: the deeper the stage, the longer the bar.
struct StagesPicture: View {
    static let stages: [(String, Double)] = [("core", 22), ("deep", 38), ("core", 30), ("rem", 18), ("core", 34), ("deep", 26),
                                             ("core", 28), ("awake", 4), ("rem", 24), ("core", 40), ("deep", 12), ("core", 36),
                                             ("rem", 30), ("awake", 5), ("core", 32), ("rem", 35), ("core", 20)]

    var body: some View {
        GeometryReader { g in
            let total = Self.stages.reduce(0) { $0 + $1.1 }
            let gap = 2.0, free = g.size.width - gap * Double(Self.stages.count - 1)
            HStack(alignment: .top, spacing: gap) {
                ForEach(Self.stages.indices, id: \.self) { i in
                    let s = Self.stages[i]
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Self.color(s.0))
                        .frame(width: max(free * s.1 / total, 1), height: g.size.height * Self.depth(s.0))
                }
            }
        }
    }

    static func color(_ s: String) -> Color {
        switch s {
        case "deep": return Onboarding.Part.sleep.color
        case "rem": return Color(hex: 0x7FD0DC)
        case "awake": return Color(hex: 0x5B6070)
        default: return Onboarding.Part.sleep.color.opacity(0.6)
        }
    }

    static func depth(_ s: String) -> Double { ["awake": 0.34, "rem": 0.58, "core": 0.78, "deep": 1.0][s] ?? 0.78 }
}

struct ExampleBars: View {
    let values: [Double]

    var body: some View {
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(values.indices, id: \.self) { i in
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 4)
                        .fill(i == values.count - 1 ? Onboarding.Part.load.color.opacity(0.45) : Onboarding.Part.load.color)
                        .frame(height: g.size.height * max(0.04, values[i] / 75))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// The in-favor/against axis with an example estimate and range.
struct ExampleAxis: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, mid = g.size.height / 2
            let share = { (years: Double) in 0.5 + years / 8 }
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.35), Color(hex: 0x252936), Theme.attention.opacity(0.3)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 6)
                    .position(x: w / 2, y: mid)
                Capsule().fill(Theme.accentLight.opacity(0.7))
                    .frame(width: (share(-0.55) - share(-2.15)) * w, height: 12)
                    .position(x: (share(-0.55) + share(-2.15)) / 2 * w, y: mid)
                Rectangle().fill(.white.opacity(0.5)).frame(width: 2, height: 18).position(x: w / 2, y: mid)
                Circle().fill(.white).overlay(Circle().stroke(Theme.card, lineWidth: 2)).frame(width: 14, height: 14)
                    .shadow(color: .white.opacity(0.8), radius: 5)
                    .position(x: share(-1.2) * w, y: mid)
            }
        }
    }
}

// MARK: - 4 · permission

struct PermissionPage: View {
    let text: Onboarding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(caption: text.permissionCaption, title: text.permissionTitle)
            Label(text.promise, systemImage: "lock")
                .scaledFont(14, .bold)
                .foregroundStyle(Theme.accentText)
                .padding(.top, 12)
            VStack(spacing: 0) {
                ForEach(text.uses.indices, id: \.self) { i in
                    let use = text.uses[i]
                    HStack(spacing: 10) {
                        Text(use.data).scaledFont(14).foregroundStyle(Theme.label)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        HStack(spacing: 6) {
                            Circle().fill(use.part.color).frame(width: 8, height: 8)
                            Text(use.partName).scaledFont(13, .heavy).foregroundStyle(Theme.label)
                        }
                        .fixedSize()
                    }
                    .padding(.vertical, 11)
                    if i < text.uses.count - 1 { Divider().overlay(Color.white.opacity(0.06)) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
            .padding(.top, 28)
            Text(text.permissionNote)
                .scaledFont(13)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 20)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 5 · reading the history

struct PreparationPage: View {
    @EnvironmentObject var model: AppModel
    let text: Onboarding

    var done: Preparation? {
        guard model.status == .idle, model.source == .health else { return nil }
        return model.board?.preparation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(caption: text.preparationCaption, title: done?.title ?? text.reading, lead: done?.lead ?? text.readingLead)
            VStack(spacing: 0) {
                let names = done?.rows.map(\.name) ?? text.readingRows
                ForEach(names.indices, id: \.self) { i in
                    let row = done?.rows[i]
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(names[i]).scaledFont(14, .bold).foregroundStyle(Theme.label)
                            Spacer()
                            Text(row?.count ?? "").scaledFont(12).monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                        ProgressBar(share: row?.share ?? (model.progress ?? 0), lit: row.map { !$0.complete } ?? true)
                    }
                    .padding(.vertical, 11)
                    if i < names.count - 1 { Divider().overlay(Color.white.opacity(0.06)) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
            .padding(.top, 24)
            if let pills = done?.pills {
                FlowPills(pills: pills).padding(.top, 20)
            }
            if case .failed(let message) = model.status {
                Text(message).font(.footnote).foregroundStyle(Theme.attentionText).padding(.top, 16)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.progress)
    }
}

struct ProgressBar: View {
    let share: Double
    let lit: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(lit ? Theme.accentLight : Theme.accent.opacity(0.55))
                    .frame(width: g.size.width * min(max(share, 0), 1))
                    .shadow(color: lit ? Theme.accent.opacity(0.9) : .clear, radius: 5)
            }
        }
        .frame(height: 6)
    }
}

/// The parts' readiness, in the order Recovery, Sleep, Load, Healthspan: two to a line.
struct FlowPills: View {
    let pills: [Preparation.Pill]
    static let parts: [Onboarding.Part] = [.recovery, .sleep, .load, .healthspan]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(stride(from: 0, to: pills.count, by: 2)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(start..<min(start + 2, pills.count), id: \.self) { i in
                        Pill(text: pills[i].text, dot: Self.parts[min(i, Self.parts.count - 1)].color, hollow: !pills[i].ready)
                    }
                }
            }
        }
    }
}
