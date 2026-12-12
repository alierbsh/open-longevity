import Presentation
import SwiftUI

/// Settings (design B_Settings): what stays on the phone, how complete the data is, where it comes from.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        let t = SettingsPage.Texts(model.lang)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // The title in the serif, as on every other page; the bar keeps only Done.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).scaledFont(34, design: .serif).foregroundStyle(Theme.label)
                            .accessibilityAddTraits(.isHeader)
                        Text(t.subtitle).scaledFont(13).foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                    DesignCard {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.iphone").scaledFont(22).foregroundStyle(Theme.accentLight)
                            Text(t.privacyTitle).scaledFont(17, .semibold).foregroundStyle(Theme.label)
                        }
                        Text(t.privacy).scaledFont(14).foregroundStyle(Theme.soft).padding(.top, 8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let s = model.board?.settings, model.source != .demo {
                        DesignCard {
                            HStack {
                                Caption(text: t.coverageTitle)
                                Spacer()
                                Legend(items: [(Theme.accent, t.legend[0]), (Theme.accent.opacity(0.35), t.legend[1]), (Theme.track, t.legend[2])])
                            }
                            CoverageGrid(nights: s.nights).frame(height: 7 * 14).padding(.top, 10)
                                .chartAccessibility(t.coverageTitle, s.coverage)
                            Note(text: s.coverage).padding(.top, 8)
                        }
                    }
                    DesignCard {
                        Caption(text: t.dataTitle)
                        if model.source == .demo {
                            Note(text: model.tr ? "Şu an örnek veri gösteriliyor: sentetik bir kişinin 200 günü."
                                                : "Showing sample data now: 200 days of a synthetic person.")
                                .padding(.top, 8)
                            SettingsRow(title: model.tr ? "Sağlık’a bağlan" : "Connect Health", systemImage: "heart") {
                                Task {
                                    await model.connectHealth()
                                    dismiss()
                                }
                            }
                            .disabled(!HealthReader.isAvailable)
                        } else {
                            Note(text: model.tr ? "Sağlık verin kullanılıyor; hepsi bu telefonda kalır."
                                                : "Your Health data is in use; all of it stays on this phone.")
                                .padding(.top, 8)
                            SettingsRow(title: model.tr ? "Şimdi güncelle" : "Update now", systemImage: "arrow.clockwise") {
                                Task { await model.sync(force: true) }
                            }
                            SettingsRow(title: t.permissions, systemImage: "heart.text.square") {
                                if let url = URL(string: "x-apple-health://") { openURL(url) }
                            }
                            SettingsRow(title: model.tr ? "Örnek veriye dön" : "Back to sample data", systemImage: "sparkles") {
                                Task { await model.useDemo() }
                            }
                        }
                        StatusBanner().padding(.top, 6)
                    }
                    DesignCard {
                        Caption(text: t.profileTitle)
                        ValueRow(title: t.age, value: "\(Int(model.profile.age))")
                        ValueRow(title: t.sex, value: model.profile.female ? t.female : t.male)
                        // Design B_Settings: words in front on Today, the numbers on the pages behind the cards.
                        Toggle(isOn: $model.calm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.tr ? "Sakin görünüm" : "Calm view").scaledFont(16).foregroundStyle(Theme.label)
                                Text(model.tr ? "Kelimeler önde, sayılar ayrıntıda" : "Words in front, numbers in the details")
                                    .scaledFont(13).foregroundStyle(Theme.secondary)
                            }
                        }
                        .tint(Theme.accent)
                        .padding(.vertical, 8)
                        // The widgets' summary can be read while the phone is locked: numbers in it are the person's choice.
                        Toggle(isOn: $model.widgetNumbers) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.widgetNumbers).scaledFont(16).foregroundStyle(Theme.label)
                                Text(t.widgetNumbersNote).scaledFont(13).foregroundStyle(Theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accent)
                        .padding(.vertical, 8)
                        SettingsRow(title: t.language, value: t.languageValue, systemImage: nil) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        Note(text: t.profileNote).padding(.top, 10)
                    }
                    DesignCard {
                        Caption(text: t.aboutTitle)
                        SettingsRow(title: t.introduction, systemImage: "rectangle.stack") {
                            Task {
                                dismiss()
                                try? await Task.sleep(for: .milliseconds(450))
                                model.showOnboarding()
                            }
                        }
                        SettingsRow(title: t.source, value: "GitHub", systemImage: nil) {
                            if let url = URL(string: "https://github.com/alierbsh/open-longevity") { openURL(url) }
                        }
                        ValueRow(title: t.version,
                                 value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                    }
                    Note(text: t.disclaimer).padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .background(ScreenBackground())
            .navigationTitle(t.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.tr ? "Bitti" : "Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// A tappable row: a title, an optional value, a chevron.
struct SettingsRow: View {
    let title: String
    var value: String? = nil
    let systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage).scaledFont(15).foregroundStyle(Theme.accentLight).frame(width: 22)
                }
                Text(title).scaledFont(16).foregroundStyle(Theme.label)
                Spacer()
                if let value { Text(value).scaledFont(15).foregroundStyle(Theme.secondary) }
                Image(systemName: "chevron.right").scaledFont(12, .semibold).foregroundStyle(Theme.secondary)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title).scaledFont(16).foregroundStyle(Theme.label)
            Spacer()
            Text(value).scaledFont(15).monospacedDigit().foregroundStyle(Theme.secondary)
        }
        .padding(.vertical, 11)
    }
}

/// Thirteen weeks of nights: a column per week, oldest on the left.
struct CoverageGrid: View {
    let nights: [SettingsPage.Night]

    var body: some View {
        GeometryReader { g in
            let columns = (nights.count + 6) / 7
            let gap: CGFloat = 3
            let cell = Self.cell(g.size, columns: columns, gap: gap)
            HStack(alignment: .top, spacing: gap) {
                ForEach(0..<columns, id: \.self) { c in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { r in
                            let i = c * 7 + r
                            RoundedRectangle(cornerRadius: 3)
                                .fill(i < nights.count ? Self.color(nights[i]) : .clear)
                                .frame(width: cell, height: cell)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// The side of a square that fits the weeks across and the 7 days down.
    static func cell(_ size: CGSize, columns: Int, gap: CGFloat) -> CGFloat {
        let across: CGFloat = (size.width - gap * CGFloat(columns - 1)) / CGFloat(max(columns, 1))
        let down: CGFloat = (size.height - gap * 6) / 7
        return min(across, down)
    }

    static func color(_ n: SettingsPage.Night) -> Color {
        switch n {
        case .full: return Theme.accent
        case .partial: return Theme.accent.opacity(0.35)
        case .none: return Theme.track
        }
    }
}
