import SwiftUI

struct ScreenBackground: View {
    var body: some View {
        LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom], startPoint: .top, endPoint: .center)
            .ignoresSafeArea()
    }
}

struct Card<Content: View>: View {
    var glow: Color?
    let content: Content

    init(glow: Color? = nil, @ViewBuilder _ content: () -> Content) {
        self.glow = glow
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Theme.card)
                    .overlay {
                        if let glow {
                            RadialGradient(colors: [glow.opacity(0.28), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                    }
            }
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

struct Caption: View {
    let text: String

    var body: some View {
        // Uppercase by the app's language: Turkish "i" becomes "İ".
        Text(text.uppercased(with: Locale(identifier: AppModel.shared.lang.rawValue)))
            .scaledFont(11, .bold)
            .kerning(0.7)
            .foregroundStyle(Theme.secondary)
    }
}

/// A design size in points that grows with Dynamic Type like the nearest text style does.
struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(_ size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: Self.style(size))
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }

    /// The text style whose default size is closest to the design size.
    static func style(_ size: CGFloat) -> Font.TextStyle {
        switch size {
        case 34...: return .largeTitle
        case 28..<34: return .title
        case 22..<28: return .title2
        case 19..<22: return .title3
        case 17..<19: return .body
        case 16..<17: return .callout
        case 14..<16: return .subheadline
        case 13..<14: return .footnote
        case 12..<13: return .caption
        default: return .caption2
        }
    }
}

extension View {
    func scaledFont(_ size: CGFloat, _ weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size, weight: weight, design: design))
    }

    /// Chart labels grow with the text, but only so far: the drawing keeps its size.
    func chartTextLimit() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Grid columns that drop to fewer as the text grows.
func flexibleColumns(_ count: Int, spacing: CGFloat, _ size: DynamicTypeSize) -> [GridItem] {
    Array(repeating: GridItem(.flexible(), spacing: spacing), count: size.isAccessibilitySize ? max(1, count / 2) : count)
}

struct BigNumber: View {
    let text: String
    var size: CGFloat = 44
    var color: Color = Theme.label

    var body: some View {
        Text(text)
            .scaledFont(size, .heavy)
            .monospacedDigit()
            .foregroundStyle(color)
    }
}

/// Reading history or an error, above the content.
struct StatusBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        switch model.status {
        case .idle:
            EmptyView()
        case .reading:
            VStack(alignment: .leading, spacing: 6) {
                if let share = model.progress {
                    let percent = Int((share * 100).rounded())
                    ProgressView(value: share)
                        .tint(Theme.accentLight)
                    Text(model.tr ? "Geçmiş okunuyor · %\(percent)" : "Reading your history · \(percent)%")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.soft)
                } else {
                    ProgressView()
                }
                Text(model.tr ? "İlk seferde birkaç dakika sürebilir; uygulama açık kalsın." : "The first time can take a few minutes; keep the app open.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.vertical, 6)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(Theme.attentionText)
        }
    }
}

struct DemoBadge: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.source == .demo {
            Text(model.tr ? "Örnek veri" : "Sample data")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.card2, in: Capsule())
                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                .foregroundStyle(Theme.soft)
        }
    }
}

extension EnvironmentValues {
    /// Where a card's zoom into its page starts (the Today tab's cards).
    @Entry var zoomSpace: Namespace.ID? = nil
}

/// A page opened from inside another page: it slides in rather than zooming out of a Today card.
struct PlainDetail: Hashable {
    let kind: DetailKind
}

/// Shared frame of the three tabs: the tab's scene edge to edge under the status bar, with the date (or the tab's
/// name) and the settings button over it, then the rows and cards; pull to refresh. The navigation bar stays
/// hidden on the tab itself; pages pushed from it have their own.
struct Screen<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let subtitle: String?
    let days: Bool
    /// The scene at the top, for the size the screen gives it (it may make itself taller).
    let hero: ((CGSize) -> AnyView)?
    /// Beside the settings button: Today's way back to today.
    let accessory: AnyView?
    let content: Content
    @State private var settings = false
    @State private var path = NavigationPath()
    @State private var position = ScrollPosition(edge: .top)
    @Namespace private var zoom

    init(_ title: String, subtitle: String? = nil, days: Bool = false, hero: ((CGSize) -> AnyView)? = nil, accessory: AnyView? = nil,
         @ViewBuilder _ content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.days = days
        self.hero = hero
        self.accessory = accessory
        self.content = content()
    }

    /// A scene's height on a screen this tall: about three fifths of it.
    static func heroHeight(_ screen: CGFloat) -> CGFloat { min(max((screen * 0.62).rounded(), 500), 600) }

    var body: some View {
        GeometryReader { outer in
            let top = outer.safeAreaInsets.top
            let screen = outer.size.height + top + outer.safeAreaInsets.bottom
            NavigationStack(path: $path) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let hero {
                            hero(CGSize(width: outer.size.width, height: Self.heroHeight(screen)))
                                .overlay(alignment: .top) { header(overScene: true).padding(.top, top + 6) }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            if hero == nil { header(overScene: false) }
                            StatusBanner()
                            content
                        }
                        .padding(.horizontal, hero == nil ? 16 : 20)
                        .padding(.bottom, 32)
                    }
                }
                .scrollPosition($position)
                .ignoresSafeArea(edges: hero == nil ? [] : .top)
                // Rows scrolling up under the clock fade into the night first.
                .overlay(alignment: .top) {
                    if hero != nil {
                        LinearGradient(colors: [Theme.night, Theme.night.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: top + 14)
                            .ignoresSafeArea(edges: .top)
                            .allowsHitTesting(false)
                    }
                }
                .background(ScreenBackground())
                // Hidden here, but the back button of pushed pages reads it.
                .navigationTitle(title)
                .toolbar(.hidden, for: .navigationBar)
                .refreshable { await model.refresh() }
                .sheet(isPresented: $settings) { SettingsView().environmentObject(model) }
                .environment(\.zoomSpace, zoom)
                // At the stack's root, where it stays put while the cards above it update.
                .navigationDestination(for: DetailKind.self) { kind in
                    DetailView(kind: kind).navigationTransition(.zoom(sourceID: kind, in: zoom))
                }
                .navigationDestination(for: PlainDetail.self) { DetailView(kind: $0.kind) }
            }
        }
        .task {
            // The README's pictures: a page over Today, or a tab's lower cards.
            if days, let kind = ScreenshotMode.detail, path.isEmpty { path.append(PlainDetail(kind: kind)) }
            if ScreenshotMode.detail == nil, let y = ScreenshotMode.scroll {
                // After the sample person is worked out: before that the page is too short to scroll.
                while model.board == nil && !Task.isCancelled { try? await Task.sleep(for: .seconds(0.5)) }
                try? await Task.sleep(for: .seconds(1.5))
                position.scrollTo(y: y)
            }
        }
    }

    @ViewBuilder func header(overScene: Bool) -> some View {
        HStack(alignment: overScene ? .center : .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                if overScene {
                    Text(title).scaledFont(17, .semibold).foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                    // Sample data says so under the date; otherwise when it was last updated.
                    let line = model.source == .demo && !ScreenshotMode.on ? (model.tr ? "örnek veri" : "sample data") : subtitle
                    if let line {
                        Text(line).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                } else {
                    if let subtitle {
                        Text(subtitle).scaledFont(13, .semibold).monospacedDigit().foregroundStyle(Theme.secondary)
                            .contentTransition(.numericText())
                    }
                    Text(title).scaledFont(34, .heavy).foregroundStyle(Theme.label)
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 8)
            if !overScene, !ScreenshotMode.on { DemoBadge().padding(.bottom, 8) }
            if let accessory { accessory }
            Button { settings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .scaledFont(17, .medium)
                    .foregroundStyle(Theme.label)
                    .frame(width: 40, height: 40)
            }
            // Glass only on what floats over the page: this button, the lens's label, the way back to today.
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel(model.tr ? "Ayarlar" : "Settings")
            .padding(.bottom, overScene ? 0 : 2)
        }
        .padding(.horizontal, overScene ? 20 : 4)
        .padding(.top, overScene ? 0 : 10)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// The day pill (design): the previous day, back to today, the next day.
struct DayPill: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Button { model.step(-1) } label: {
                Image(systemName: "chevron.left").scaledFont(15, .semibold).frame(width: 38, height: 40)
            }
            .disabled(!model.canGoBack)
            .accessibilityLabel(model.tr ? "Önceki gün" : "Previous day")
            if model.shownDay != nil {
                Button { model.showDay(nil) } label: {
                    Text(model.tr ? "Bugün" : "Today").scaledFont(13, .bold).padding(.horizontal, 4).frame(height: 40)
                }
                .accessibilityLabel(model.tr ? "Bugüne dön" : "Back to today")
            }
            Button { model.step(1) } label: {
                Image(systemName: "chevron.right").scaledFont(15, .semibold).frame(width: 38, height: 40)
            }
            .disabled(!model.canGoForward)
            .accessibilityLabel(model.tr ? "Sonraki gün" : "Next day")
        }
        .foregroundStyle(Theme.label)
        .glassEffect(.regular.interactive(), in: Capsule())
        .animation(.snappy, value: model.shownDay == nil)
    }
}
