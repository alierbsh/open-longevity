import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(model.tr ? "Veri" : "Data") {
                    if model.source == .demo {
                        Text(model.tr ? "Şu an örnek veri gösteriliyor: sentetik bir kişinin 200 günü."
                                      : "Showing sample data now: 200 days of a synthetic person.")
                            .font(.footnote)
                        Button(model.tr ? "Sağlık'a bağlan" : "Connect Health") {
                            Task {
                                await model.connectHealth()
                                dismiss()
                            }
                        }
                        .disabled(!HealthReader.isAvailable)
                    } else {
                        Text(model.tr ? "Sağlık verin kullanılıyor; hepsi bu telefonda kalır."
                                      : "Your Health data is in use; all of it stays on this phone.")
                            .font(.footnote)
                        Button(model.tr ? "Şimdi güncelle" : "Update now") {
                            Task { await model.sync(force: true) }
                        }
                        Button(model.tr ? "Örnek veriye dön" : "Back to sample data") {
                            Task { await model.useDemo() }
                        }
                    }
                    StatusBanner()
                }
                Section(model.tr ? "Profil" : "Profile") {
                    LabeledContent(model.tr ? "Yaş" : "Age", value: "\(Int(model.profile.age))")
                    LabeledContent(model.tr ? "Cinsiyet" : "Sex",
                                   value: model.profile.female ? (model.tr ? "Kadın" : "Female") : (model.tr ? "Erkek" : "Male"))
                    Text(model.tr ? "Sağlık'tan okunur; orada yoksa 30 yaş ve erkek varsayılır."
                                  : "Read from Health; if it has none, 30 and male are assumed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section(model.tr ? "Hakkında" : "About") {
                    LabeledContent(model.tr ? "Sürüm" : "Version",
                                   value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                    Link(model.tr ? "Açık kaynak (MIT) · GitHub" : "Open source (MIT) · GitHub",
                         destination: URL(string: "https://github.com/alierbsh/open-longevity")!)
                    Button(model.tr ? "İlk açılışı yeniden göster" : "Show the introduction again") {
                        Task {
                            dismiss()
                            try? await Task.sleep(for: .milliseconds(450))
                            model.showOnboarding()
                        }
                    }
                }
            }
            .navigationTitle(model.tr ? "Ayarlar" : "Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.tr ? "Bitti" : "Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
