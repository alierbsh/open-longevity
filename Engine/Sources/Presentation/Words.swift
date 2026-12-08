import Engine

/// The words of the design: a word before a number, the person's own range as the measure.
public enum Words {
    /// Recovery's word from its level (−2…2).
    public static func level(_ l: Int?, _ lang: Language) -> String {
        switch (l ?? 0, lang) {
        case (...(-2), .tr): return "Alışılmışın çok altında"
        case (-1, .tr): return "Alışılmışın altında"
        case (0, .tr): return "Alışılmış"
        case (1, .tr): return "Alışılmışın üstünde"
        case (2..., .tr): return "Alışılmışın çok üstünde"
        case (...(-2), .en): return "Well below usual"
        case (-1, .en): return "Below usual"
        case (0, .en): return "Usual"
        case (1, .en): return "Above usual"
        default: return "Well above usual"
        }
    }

    /// Where a position sits on the arc: within one spread usual, within two near, beyond far.
    public enum Zone: String, Sendable, Codable { case usual, near, far }

    public static func zone(_ z: Double) -> Zone { abs(z) <= 1 ? .usual : (abs(z) <= 2 ? .near : .far) }

    public static func zone(_ z: Zone, _ lang: Language) -> String {
        switch (z, lang) {
        case (.usual, .tr): return "alışılmış"
        case (.near, .tr): return "yakın"
        case (.far, .tr): return "uzak"
        case (.usual, .en): return "usual"
        case (.near, .en): return "near"
        case (.far, .en): return "far"
        }
    }

    public static func calibrating(_ lang: Language) -> String { lang == .tr ? "Kalibre oluyor" : "Calibrating" }
    public static func noData(_ lang: Language) -> String { lang == .tr ? "Veri yok" : "No data" }

    public static func input(_ i: Recovery.Input, _ lang: Language) -> String {
        switch (i, lang) {
        case (.sleepHR, .tr): return "Uyku nabzı"
        case (.resp, .tr): return "Solunum"
        case (.wtemp, .tr): return "Bilek sıcaklığı"
        case (.hrv, _): return "HRV"
        case (.sleepHR, .en): return "Sleep HR"
        case (.resp, .en): return "Respiration"
        case (.wtemp, .en): return "Wrist temp."
        }
    }

    /// A vital inside a sentence (lower case in Turkish).
    public static func vital(_ v: Monitor.Vital, _ lang: Language) -> String {
        switch (v, lang) {
        case (.sleepHR, .tr): return "uyku nabzı"
        case (.resp, .tr): return "solunum"
        case (.wtemp, .tr): return "bilek sıcaklığı"
        case (.spo2, .tr): return "oksijen"
        case (.hrv, _): return "HRV"
        case (.dayRHR, .tr): return "gündüz dinlenme nabzı"
        case (.sleepHR, .en): return "sleep HR"
        case (.resp, .en): return "respiration"
        case (.wtemp, .en): return "wrist temperature"
        case (.spo2, .en): return "oxygen"
        case (.dayRHR, .en): return "daytime resting HR"
        }
    }

    public static func bpm(_ lang: Language) -> String { lang == .tr ? "atım/dk" : "bpm" }
}
