import Engine

/// The first-run pages of the design (B_Onb1–5): welcome, how it reads, the four parts, Health permission.
/// The fifth page, reading the history, is `Preparation`.
public struct Onboarding: Sendable {
    public enum Part: Sendable { case recovery, sleep, load, healthspan }

    /// A Health data type and the part that uses it (the permission page's list).
    public struct Use: Sendable, Equatable {
        public let data: String
        public let part: Part
        public let partName: String
    }

    /// Text with some words in bold (the second page's "usual, below, above").
    public struct Run: Sendable, Equatable {
        public let text: String
        public let bold: Bool
    }

    // 1 · welcome
    public let welcomeLead: String
    public let pills: [String]
    public let start: String
    // 2 · how it reads
    public let howCaption: String
    public let howTitle: String
    public let chartCaption: String
    public let chartLegend: String
    public let usual: String
    public let above: String
    public let below: String
    public let thisMorning: String
    public let howLead: String
    public let wordsLead: [Run]
    public let next: String
    // 3 · the four parts
    public let partsCaption: String
    public let partsTitle: String
    public let partsLead: String
    public let partNames: [Part: String]
    public let partTexts: [Part: String]
    public let sampleHealthAge: String
    public let sampleHealthAgeLabel: String
    // 4 · permission
    public let permissionCaption: String
    public let permissionTitle: String
    public let promise: String
    public let uses: [Use]
    public let permissionNote: String
    public let connect: String
    public let skip: String
    // 5 · reading the history
    public let preparationCaption: String
    public let reading: String
    public let readingLead: String
    /// The rows while the history is read (Preparation's rows, before their counts).
    public let readingRows: [String]
    public let toToday: String
    public let tryAgain: String

    public init(_ lang: Language) {
        let tr = lang == .tr
        welcomeLead = tr ? "Saatinin ölçtüklerini senin geçmişine göre okur." : "Reads what your watch measures against your own history."
        pills = tr ? ["Hesap yok", "Bulut yok", "Açık kaynak"] : ["No account", "No cloud", "Open source"]
        start = tr ? "Başla" : "Start"

        howCaption = tr ? "Nasıl okur" : "How it reads"
        howTitle = tr ? "Başkasıyla değil, kendinle kıyaslar" : "Compared with you, not with others"
        chartCaption = tr ? "Son 30 gece · toparlanma" : "Last 30 nights · recovery"
        chartLegend = tr ? "senin aralığın" : "your range"
        usual = tr ? "alışılmış" : "usual"
        above = tr ? "üstünde" : "above"
        below = tr ? "altında" : "below"
        thisMorning = tr ? "bu sabah" : "this morning"
        howLead = tr ? "Her değer senin son haftalarınla karşılaştırılır. Nüfus ortalaması ya da yaş puanı yok."
                     : "Every value is compared with your own recent weeks. No population averages, no age scores."
        wordsLead = tr
            ? [Run(text: "Önce kelime gelir: ", bold: false), Run(text: "alışılmış", bold: true), Run(text: ", ", bold: false),
               Run(text: "altında", bold: true), Run(text: ", ", bold: false), Run(text: "üstünde", bold: true),
               Run(text: ". Sayılar ayrıntıda.", bold: false)]
            : [Run(text: "The word comes first: ", bold: false), Run(text: "usual", bold: true), Run(text: ", ", bold: false),
               Run(text: "below", bold: true), Run(text: ", ", bold: false), Run(text: "above", bold: true),
               Run(text: ". The numbers are in the detail.", bold: false)]
        next = tr ? "Devam" : "Continue"

        partsCaption = tr ? "Neler var" : "What's inside"
        partsTitle = tr ? "Dört şey gösterir" : "Four things"
        partsLead = tr ? "Hepsinde aynı kural: önce senin aralığın." : "The same rule in all of them: your own range first."
        partNames = tr ? [.recovery: "Toparlanma", .sleep: "Uyku", .load: "Yük", .healthspan: "Uzun vade"]
                       : [.recovery: "Recovery", .sleep: "Sleep", .load: "Load", .healthspan: "Healthspan"]
        partTexts = tr
            ? [.recovery: "Gece değerlerin, alışılmışına göre nerede.",
               .sleep: "Süre ve düzen, kendi tipik sürene göre.",
               .load: "Nabız yükün, alışılmış haftana göre.",
               .healthspan: "Alışkanlıkların, önerilere uyan birine göre."]
            : [.recovery: "Where your overnight values sit against your usual.",
               .sleep: "Duration and regularity, against your own typical night.",
               .load: "Your heart-rate load, against your usual week.",
               .healthspan: "Your habits, against someone meeting the guidelines."]
        sampleHealthAge = Format.number(28.8, decimals: 1, lang)
        sampleHealthAgeLabel = tr ? "sağlık yaşı" : "health age"

        permissionCaption = tr ? "İzin" : "Permission"
        permissionTitle = tr ? "Apple Health’ten okuması gerekiyor" : "It needs to read from Apple Health"
        promise = tr ? "Yalnız okur; yazmaz, göndermez." : "It only reads; it never writes or sends."
        let names = partNames
        func use(_ data: String, _ part: Part) -> Use { Use(data: data, part: part, partName: names[part]!) }
        uses = tr
            ? [use("Uyku nabzı, HRV, solunum, sıcaklık, SpO₂", .recovery), use("Uyku", .sleep), use("Nabız, antrenmanlar", .load),
               use("Adım, VO₂ max", .healthspan), use("Doğum tarihi, cinsiyet, kilo", .healthspan)]
            : [use("Sleeping heart rate, HRV, respiration, temperature, SpO₂", .recovery), use("Sleep", .sleep),
               use("Heart rate, workouts", .load), use("Steps, VO₂ max", .healthspan), use("Date of birth, sex, weight", .healthspan)]
        permissionNote = tr
            ? "Sistemin izin penceresi açılır; istemediğin türü kapalı bırakabilirsin. Kapalı türün yerine kart boş görünür, nedeni yazılı."
            : "The system's permission sheet opens; you can leave any type off. A card whose data is off shows empty, with the reason."
        connect = tr ? "Sağlık’a bağlan" : "Connect Health"
        skip = tr ? "Şimdilik geç" : "Not now"

        preparationCaption = tr ? "Hazırlık" : "Getting ready"
        reading = tr ? "Geçmişin okunuyor" : "Reading your history"
        readingLead = tr ? "Health’teki geçmişin bu telefonda okunuyor; birkaç saniye sürer."
                         : "Your history in Health is being read on this phone; it takes a few seconds."
        readingRows = Preparation.rowNames(lang)
        toToday = tr ? "Bugün’e geç" : "Go to Today"
        tryAgain = tr ? "Tekrar dene" : "Try again"
    }
}

/// The fifth page once the history is read: how much of each stream the last 180 days hold, and which
/// parts are ready.
public struct Preparation: Sendable, Codable, Equatable {
    public struct Row: Sendable, Codable, Equatable {
        public let name: String
        /// "176 gece" when (nearly) every day has it, else "180 günün 115’i".
        public let count: String
        /// Bar length, 0…1: full once nine in ten days have the stream.
        public let share: Double
        public let complete: Bool
    }

    public struct Pill: Sendable, Codable, Equatable {
        public let text: String
        public let ready: Bool
    }

    public let title: String
    public let lead: String
    public let rows: [Row]
    /// Recovery, Sleep, Load, Healthspan, in this order.
    public let pills: [Pill]

    /// Days looked at for the rows.
    public static let window = 180
    /// Share of days that counts as complete.
    public static let completeShare = 0.9

    /// `day` is today in the pipeline; `firstDay` its day 0 (wall-clock seconds); `historyDays` how far back was read.
    public init(_ p: Pipeline, firstDay: Int, day: Int, historyDays: Int, _ lang: Language) {
        let tr = lang == .tr
        title = tr ? "Geçmişin okundu" : "Your history is read"
        let lo = max(0, day - Self.window + 1), days = Array(lo...day), w = days.count
        func row(_ name: String, nights: Bool, _ has: (Int) -> Bool) -> Row {
            let n = days.filter(has).count
            let complete = Double(n) >= Self.completeShare * Double(w)
            let count: String
            if complete {
                count = tr ? "\(n) \(nights ? "gece" : "gün")" : "\(n) \(nights ? "nights" : "days")"
            } else {
                count = tr ? "\(w) \(nights ? "gecenin" : "günün") \(Format.trPossessive(n))" : "\(n) of \(w) \(nights ? "nights" : "days")"
            }
            return Row(name: name, count: count, share: complete ? 1 : Double(n) / Double(max(w, 1)), complete: complete)
        }
        let nt = p.nightTable, names = Self.rowNames(lang)
        rows = [
            row(names[0], nights: true) { p.nights.main[$0] != nil },
            row(names[1], nights: true) { nt[$0]?.hrTrim != nil && nt[$0]?.lnNorm != nil },
            row(names[2], nights: true) { nt[$0]?.resp != nil || nt[$0]?.wtemp != nil || nt[$0]?.spo2 != nil },
            row(names[3], nights: false) { p.daytime.load[$0].load != nil },
            row(names[4], nights: false) { p.healthspanDaily[$0].steps != nil }
        ]

        // Since when there is watch data: a night or a day's heart rate.
        let first = (0...day).first { p.nights.main[$0] != nil || nt[$0]?.hrTrim != nil || p.daytime.load[$0].load != nil }
        if let f = first {
            if f <= 7 {
                lead = tr ? "Apple Watch verin okunan \(historyDays) günün tamamında var. Aralıkların hemen oturur."
                          : "Your Apple Watch data covers all \(historyDays) days read. Your ranges settle right away."
            } else {
                let t = firstDay + f * 86_400
                lead = tr ? "Apple Watch verin \(Format.sinceTurkish(t)) beri var. Geçmiş yeterliyse aralıkların hemen oturur."
                          : "Your Apple Watch data goes back to \(Format.monthDay(t)). With enough history, your ranges settle right away."
            }
        } else {
            lead = tr ? "Health’te henüz saat verisi yok. Saatini taktıkça aralıkların oluşur."
                      : "There is no watch data in Health yet. Your ranges form as you wear your watch."
        }

        func pill(_ part: String, ready: Bool, waiting: String) -> Pill {
            Pill(text: ready ? part + (tr ? " hazır" : " ready") : part + " " + waiting, ready: ready)
        }
        let calibrating = tr ? "kalibre oluyor" : "calibrating"
        let r = p.recovery[day].status, s = p.sleep[day].status, l = p.daytime.load[day].status
        let h = p.healthspan(on: day, direction: false).assessment.state
        pills = [
            pill(tr ? "Toparlanma" : "Recovery", ready: r == .partial || r == .full, waiting: calibrating),
            pill(tr ? "Uyku" : "Sleep", ready: s == .partial || s == .full, waiting: calibrating),
            pill(tr ? "Yük" : "Load", ready: l == .full, waiting: calibrating),
            pill(tr ? "Uzun vade" : "Healthspan", ready: h == .partial || h == .early || h == .full,
                 waiting: tr ? "hesaplanıyor" : "being worked out")
        ]
    }

    public static func rowNames(_ lang: Language) -> [String] {
        lang == .tr ? ["Uyku", "Gece nabzı ve HRV", "Solunum, sıcaklık, SpO₂", "Nabız ve antrenmanlar", "Adım ve VO₂ max"]
                    : ["Sleep", "Night heart rate and HRV", "Respiration, temperature, SpO₂", "Heart rate and workouts", "Steps and VO₂ max"]
    }
}
