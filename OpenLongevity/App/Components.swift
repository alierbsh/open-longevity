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
            .font(.system(size: 11, weight: .bold))
            .kerning(0.7)
            .foregroundStyle(Theme.secondary)
    }
}

struct BigNumber: View {
    let text: String
    var size: CGFloat = 44
    var color: Color = Theme.label

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .heavy, design: .default))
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
                        .tint(Theme.purpleLight)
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

/// Shared frame of the three tabs (design): a big title with the settings button beside it, an optional line
/// above the title, pull to refresh. The navigation bar stays hidden on the tab itself; pages pushed from it
/// have their own.
struct Screen<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let subtitle: String?
    let content: Content
    @State private var settings = false

    init(_ title: String, subtitle: String? = nil, @ViewBuilder _ content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    StatusBanner()
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .background(ScreenBackground())
            // Hidden here, but the back button of pushed pages reads it.
            .navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await model.refresh() }
            .sheet(isPresented: $settings) { SettingsView().environmentObject(model) }
            // At the stack's root, where it stays put while the cards above it update.
            .navigationDestination(for: DetailKind.self) { DetailView(kind: $0) }
        }
    }

    var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                if let subtitle {
                    Text(subtitle).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.secondary)
                }
                Text(title).font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.label)
            }
            Spacer(minLength: 8)
            DemoBadge().padding(.bottom, 8)
            Button { settings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.label)
                    .frame(width: 40, height: 40)
                    .background(Color(hex: 0x282C38).opacity(0.6), in: Circle())
                    .overlay(Circle().stroke(Theme.line, lineWidth: 0.5))
            }
            .accessibilityLabel(model.tr ? "Ayarlar" : "Settings")
            .padding(.bottom, 2)
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}
