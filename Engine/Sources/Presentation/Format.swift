import Foundation

/// The app's two languages. Turkish: decimal comma, percent sign first, `.` between thousands.
/// English: decimal point, percent sign last, `,` between thousands. Clocks are 24-hour in both.
public enum Language: String, CaseIterable, Sendable, Codable {
    case tr, en
}

/// Numbers, durations, clocks and dates written the way the approved design writes them.
public enum Format {
    static let minus = "\u{2212}"

    /// What a value that cannot be written shows (not finite, or too large for a whole number): never a crash.
    public static let missing = "–"

    /// Largest magnitude written as a number; whole-number conversions of anything larger would trap.
    static let largest = 1e15

    /// `decimals` places, rounded half away from zero; `signed` writes a plus sign before positives.
    public static func number(_ x: Double, decimals: Int = 0, signed: Bool = false, _ lang: Language) -> String {
        let places = min(max(decimals, 0), 6)
        let scale = pow(10, Double(places))
        guard x.isFinite, abs(x) * scale < largest else { return missing }
        let rounded = (abs(x) * scale).rounded(.toNearestOrAwayFromZero)
        let whole = Int(rounded / scale)
        let fraction = Int(rounded.truncatingRemainder(dividingBy: scale))
        var digits = String(whole)
        if whole >= 10_000 {
            var grouped = ""
            for (i, c) in digits.reversed().enumerated() {
                if i > 0 && i % 3 == 0 { grouped.append(lang == .tr ? "." : ",") }
                grouped.append(c)
            }
            digits = String(grouped.reversed())
        }
        if places > 0 {
            let f = String(fraction)
            digits += (lang == .tr ? "," : ".") + String(repeating: "0", count: max(places - f.count, 0)) + f
        }
        let zero = rounded == 0
        if x < 0 && !zero { return minus + digits }
        return signed && !zero ? "+" + digits : digits
    }

    /// 18 → "%18" (Turkish) or "18%" (English).
    public static func percent(_ x: Double, _ lang: Language) -> String {
        let n = number(x, lang)
        return lang == .tr ? "%" + n : n + "%"
    }

    /// 425 → "7 sa 05 dk" / "7 h 05 min"; under an hour "15 dk" / "15 min"; whole hours "7 sa" / "7 h".
    public static func duration(minutes: Double, _ lang: Language) -> String {
        guard minutes.isFinite, abs(minutes) < largest else { return missing }
        let total = Int(minutes.rounded(.toNearestOrAwayFromZero))
        let h = total / 60, m = total % 60
        let (hu, mu) = lang == .tr ? ("sa", "dk") : ("h", "min")
        if h == 0 { return "\(m) \(mu)" }
        if m == 0 { return "\(h) \(hu)" }
        return "\(h) \(hu) \(m < 10 ? "0" : "")\(m) \(mu)"
    }

    /// 440 → "7:20" (a typical length, not a clock).
    public static func hoursMinutes(_ minutes: Double) -> String {
        guard minutes.isFinite, abs(minutes) < largest else { return missing }
        let total = Int(minutes.rounded(.toNearestOrAwayFromZero))
        return "\(total / 60):\(total % 60 < 10 ? "0" : "")\(total % 60)"
    }

    /// Wall-clock seconds (local time numbered as if it were UTC) → "23:48".
    public static func clock(_ t: Int) -> String {
        let s = ((t % 86_400) + 86_400) % 86_400
        let h = s / 3600, m = s % 3600 / 60
        return "\(h < 10 ? "0" : "")\(h):\(m < 10 ? "0" : "")\(m)"
    }

    /// A calendar day from wall-clock seconds.
    public struct Day: Sendable, Equatable {
        public let year: Int, month: Int, day: Int
        /// 0 = Monday … 6 = Sunday.
        public let weekday: Int

        public init(_ t: Int) {
            let z = (t >= 0 ? t / 86_400 : (t - 86_399) / 86_400)
            weekday = ((z + 3) % 7 + 7) % 7     // 1970-01-01 was a Thursday
            // Days to civil date (H. Hinnant).
            let zz = z + 719_468
            let era = (zz >= 0 ? zz : zz - 146_096) / 146_097
            let doe = zz - era * 146_097
            let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
            let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
            let mp = (5 * doy + 2) / 153
            day = doy - (153 * mp + 2) / 5 + 1
            month = mp < 10 ? mp + 3 : mp - 9
            year = yoe + era * 400 + (month <= 2 ? 1 : 0)
        }
    }

    static let weekdaysShort: [Language: [String]] = [.tr: ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"],
                                                      .en: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]]
    static let weekdaysLong: [Language: [String]] = [
        .tr: ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"],
        .en: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]]
    static let monthsShort: [Language: [String]] = [
        .tr: ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"],
        .en: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]]
    static let monthsLong: [Language: [String]] = [
        .tr: ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"],
        .en: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
              "December"]]

    /// "7 Ara" / "Dec 7".
    public static func dayMonth(_ t: Int, _ lang: Language) -> String {
        let d = Day(t), m = monthsShort[lang]![d.month - 1]
        return lang == .tr ? "\(d.day) \(m)" : "\(m) \(d.day)"
    }

    /// "June 10" (English, the month written out).
    public static func monthDay(_ t: Int) -> String {
        let d = Day(t)
        return "\(monthsLong[.en]![d.month - 1]) \(d.day)"
    }

    /// "10 Haziran’dan": a date with the ablative ending, for "… beri".
    public static func sinceTurkish(_ t: Int) -> String {
        let d = Day(t)
        let ending = ["’tan", "’tan", "’tan", "’dan", "’tan", "’dan", "’dan", "’tan", "’den", "’den", "’dan", "’tan"][d.month - 1]
        return "\(d.day) \(monthsLong[.tr]![d.month - 1])\(ending)"
    }

    /// "Pzt 7 Ara" / "Mon, Dec 7".
    public static func shortDate(_ t: Int, _ lang: Language) -> String {
        let w = weekdaysShort[lang]![Day(t).weekday]
        return lang == .tr ? "\(w) \(dayMonth(t, lang))" : "\(w), \(dayMonth(t, lang))"
    }

    /// "Pazartesi, 7 Aralık" / "Monday, December 7".
    public static func longDate(_ t: Int, _ lang: Language) -> String {
        let d = Day(t), w = weekdaysLong[lang]![d.weekday], m = monthsLong[lang]![d.month - 1]
        return lang == .tr ? "\(w), \(d.day) \(m)" : "\(w), \(m) \(d.day)"
    }

    /// "Pazartesi, 7 Aralık · 16:05" / "Monday, December 7 · 16:05".
    public static func dateTime(_ t: Int, _ lang: Language) -> String {
        "\(longDate(t, lang)) · \(clock(t))"
    }

    /// "21:30’dan", "22:00’den", "21:45’ten": a clock time with the Turkish ablative, by how its last number is read
    /// (the minutes, or the hour on the hour).
    public static func clockFromTurkish(_ t: Int) -> String {
        let c = clock(t)
        let parts = c.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return c }
        let n = parts[1] == 0 ? parts[0] : parts[1]
        let ones = ["sıfır", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
        let tens = ["", "on", "yirmi", "otuz", "kırk", "elli"]
        let word = n % 10 == 0 && n > 0 ? tens[min(n / 10, 5)] : ones[n % 10]
        let back = word.last { "aeıioöuü".contains($0) }.map { "aıou".contains($0) } ?? true
        let hard = word.last.map { "çfhkpsşt".contains($0) } ?? false
        return c + "’" + (hard ? "t" : "d") + (back ? "an" : "en")
    }

    /// Turkish possessive after a number: 4’ü, 6’sı, 180’i (vowel harmony of the number's last word).
    public static func trPossessive(_ n: Int) -> String {
        let ones = ["sıfır", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
        let tens = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]
        let a = abs(n)
        let word: String
        if a == 0 { word = ones[0] }
        else if a % 10 != 0 { word = ones[a % 10] }
        else if a % 100 != 0 { word = tens[a % 100 / 10] }
        else if a % 1000 != 0 { word = "yüz" }
        else if a % 1_000_000 != 0 { word = "bin" }
        else { word = "milyon" }
        let vowels: [Character: String] = ["a": "ı", "ı": "ı", "e": "i", "i": "i", "o": "u", "u": "u", "ö": "ü", "ü": "ü"]
        let last = word.last { vowels[$0] != nil }!
        let suffix = vowels[last]!
        let endsInVowel = vowels[word.last!] != nil
        return "\(n)’\(endsInVowel ? "s" : "")\(suffix)"
    }
}
