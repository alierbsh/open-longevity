import Foundation
import Engine

/// Settings (design B_Settings): what stays on the phone and how complete the last 13 weeks are.
public struct SettingsPage: Sendable, Codable {
    public enum Night: Int, Sendable, Codable { case none, partial, full }

    /// The words, which need no data.
    public struct Texts: Sendable, Codable {
        public let title: String
        public let subtitle: String
        public let privacyTitle: String
        public let privacy: String
        public let coverageTitle: String
        public let legend: [String]
        public let dataTitle: String
        public let profileTitle: String
        public let age: String
        public let sex: String
        public let male: String
        public let female: String
        public let language: String
        public let languageValue: String
        public let profileNote: String
        /// The switch for numbers on widgets and what turning it on means.
        public let widgetNumbers: String
        public let widgetNumbersNote: String
        public let aboutTitle: String
        public let permissions: String
        public let introduction: String
        public let source: String
        public let version: String
        public let disclaimer: String

        public init(_ lang: Language) {
            let tr = lang == .tr
            title = tr ? "Ayarlar" : "Settings"
            subtitle = tr ? "Veri nereden geliyor, neyi değiştirebilirim" : "Where the data comes from, what I can change"
            privacyTitle = tr ? "Her şey bu telefonda" : "Everything stays on this phone"
            privacy = tr ? "Hesap yok, sunucu yok. Open Longevity Apple Sağlık’tan yalnız okur; hesaplar bu cihazda kalır."
                         : "No account, no server. Open Longevity only reads from Apple Health; the calculations stay on this device."
            coverageTitle = tr ? "Veri kapsamı · son 13 hafta" : "Data coverage · last 13 weeks"
            legend = tr ? ["tam", "kısmi", "yok"] : ["complete", "partial", "none"]
            dataTitle = tr ? "Veri" : "Data"
            profileTitle = tr ? "Profil ve görünüm" : "Profile and display"
            age = tr ? "Yaş" : "Age"
            sex = tr ? "Biyolojik cinsiyet" : "Biological sex"
            male = tr ? "Erkek" : "Male"
            female = tr ? "Kadın" : "Female"
            language = tr ? "Dil" : "Language"
            languageValue = tr ? "Türkçe" : "English"
            profileNote = tr ? "Yaş ve cinsiyet Sağlık’tan okunur; yoksa 30 ve erkek varsayılır. Yalnız Uzun vade’de, VO₂ max’ın beklenen değeri için kullanılır. Dil telefonun dilini izler."
                             : "Age and sex are read from Health; without them 30 and male are assumed. They are used only in Healthspan, for the expected VO₂ max. The language follows the phone's."
            widgetNumbers = tr ? "Widget’larda sayılar" : "Numbers on widgets"
            widgetNumbersNote = tr ? "HRV, uyku nabzı, solunum ve bilek sıcaklığı widget’larda ve saatte sayıyla da görünür. Kilit ekranındaki widget telefon açılmadan okunabilir."
                                   : "HRV, sleeping heart rate, breathing and wrist temperature also show as numbers on widgets and the watch. A Lock Screen widget can be read without unlocking the phone."
            aboutTitle = tr ? "Veri ve hakkında" : "Data and about"
            permissions = tr ? "Sağlık’ta izinleri aç" : "Open permissions in Health"
            introduction = tr ? "İlk açılışı yeniden göster" : "Show the introduction again"
            source = tr ? "Kaynak kodu" : "Source code"
            version = tr ? "Sürüm" : "Version"
            disclaimer = tr ? "Open Longevity tıbbi cihaz değildir; teşhis ya da tedavi için kullanılmaz. Değerler kendi geçmişine göre okunur."
                            : "Open Longevity is not a medical device; it isn't for diagnosis or treatment. Values are read against your own history."
        }
    }

    /// The last 91 nights, oldest first: a week per column.
    public let nights: [Night]
    public let coverage: String

    public init(_ p: Pipeline, firstDay: Int, day d: Int, _ lang: Language) {
        let tr = lang == .tr
        let days = Array((d - 90)...d)
        nights = days.map { n in
            guard n >= 0, n < p.recovery.count else { return .none }
            let inputs = p.recovery[n].inputs
            if inputs == 4 && p.nights.main[n] != nil { return .full }
            return inputs > 0 || p.nights.main[n] != nil ? .partial : .none
        }
        let full = nights.filter { $0 == .full }.count, partial = nights.filter { $0 == .partial }.count
        var text = tr ? "91 gecenin \(Format.trPossessive(full)) tam" : "\(full) of 91 nights complete"
        if partial > 0 { text += tr ? ", \(Format.trPossessive(partial)) kısmi." : ", \(partial) partial." } else { text += "." }
        if let k = nights.lastIndex(of: .none), days[k] >= 0 {
            let date = Format.dayMonth(firstDay + days[k] * 86_400, lang)
            text += tr ? " Son boş gece \(date): saat takılmamış olabilir." : " Last empty night \(date): the watch may not have been worn."
        }
        coverage = text
    }
}
