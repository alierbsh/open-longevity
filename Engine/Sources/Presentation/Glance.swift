import Engine

/// What widgets and the watch read: words, positions and the few scores the design's widgets show (last
/// night's sleep, the 7-day load, Body Age). No samples, and no vital values unless the person asked for numbers
/// on widgets in Settings (research/10, decision 11, as changed on 12 December 2026): the file can be read while
/// the phone is locked, so that choice is theirs and starts off. Small enough to write after every update.
public struct Glance: Sendable, Codable, Equatable {
    public let day: Int
    /// Wall-clock time of the update.
    public let updated: Int?
    /// The language the app wrote it in, so the widget speaks the same one.
    public var lang: Language?
    public let recovery: Recovery.Status
    public let recoveryLevel: Int?
    /// −3…3 on the arc.
    public let recoveryPosition: Double?
    public let sleep: Sleep.Status
    /// Last night against the typical night: −1 shorter, 0 about the same, +1 longer.
    public let sleepAgainstTypical: Int?
    public let load: Load.Status
    /// The last 7 days against the usual week: −1, 0, +1.
    public let loadLabel: Int?
    /// Two or more night vitals out of range.
    public let vitalsFlag: Bool?
    /// Last night asleep and a typical night, minutes; onset and wake, wall-clock seconds.
    public var sleepMinutes: Double?
    public var typicalMinutes: Double?
    public var sleepOnset: Int?
    public var sleepWake: Int?
    /// The 7-day load and each of the last 7 days, oldest first, ending today.
    public var loadWeek: Double?
    public var loadDays: [Double?]?
    /// Body Age (the health age) with its range, and the completed years it is read against.
    public var healthAge: Double?
    public var healthAgeLow: Double?
    public var healthAgeHigh: Double?
    public var age: Int?

    /// A row: where the night sits on its line, and on which side of the usual range. The glance can be read while
    /// the phone is locked, so a row carries its place and nothing measured, unless the person asked for numbers
    /// on widgets: then also the value as Today writes it and the ends of its usual range.
    public struct Mark: Sendable, Codable, Equatable {
        public let kind: Trail.Measure.Kind
        public let side: Int?
        public let dot: Double?
        public let from: Double?
        public let to: Double?
        /// "59" and "ms", "−0,1" and "°C", "7:48" and "sa"; nil without the person's choice or a measurement.
        public var value: String? = nil
        public var unit: String? = nil
        /// The ends of the usual range as written: "44" and "56".
        public var low: String? = nil
        public var high: String? = nil

        /// "59 ms", "7:48 sa", "247": the value with its unit.
        public var number: String? {
            guard let value else { return nil }
            guard let unit, !unit.isEmpty else { return value }
            return value + " " + unit
        }
    }

    /// Today's six rows as marks: HRV, sleeping heart rate, breathing, wrist temperature, sleep, load.
    public var marks: [Mark]? = nil
    /// The last nights' places on the band of the usual range (0 its middle, ±1 its edges), oldest first.
    public var trail: [Double?]? = nil

    public func mark(_ kind: Trail.Measure.Kind) -> Mark? { marks?.first { $0.kind == kind } }

    /// The same glance with each row's number, taken from the night's rows as Today writes them (in the language
    /// the app shows): what the widgets and the watch read once the person turned numbers on in Settings.
    public func numbered(_ rows: [Trail.Measure]) -> Glance {
        var copy = self
        copy.marks = marks?.map { mark in
            guard let row = rows.first(where: { $0.kind == mark.kind }) else { return mark }
            var numbered = mark
            numbered.value = row.value
            numbered.unit = row.value == nil ? nil : row.unit
            numbered.low = row.low
            numbered.high = row.high
            return numbered
        }
        return copy
    }

    /// "Her zamanki gibisin": the hero's headline, for the widgets.
    public func headline(_ lang: Language) -> String { Trail.headline(recovery, level: recoveryLevel, past: false, lang) }

    /// Which side of the usual range the night sits on (−1 under, 0 inside, 1 over); nil while it has no place.
    public var side: Int? { recoveryLevel.map { $0 > 0 ? 1 : ($0 < 0 ? -1 : 0) } }

    /// "Yaşından biraz genç duruyorsun": Body Age against the person's age, once there is one.
    public func healthAgeStand(_ lang: Language) -> String? {
        guard let h = healthAge, let a = age else { return nil }
        return HealthspanPage.stand(h, age: a, lang)
    }

    /// The Healthspan picture's arcs for a widget: one a year, the age, Body Age and its range.
    public func rings(_ lang: Language) -> HealthspanPage.Rings? {
        guard let a = age, a > 0, a <= HealthspanPage.Rings.oldest else { return nil }
        return HealthspanPage.Rings(age: a, body: healthAge, low: healthAgeLow, high: healthAgeHigh, lang)
    }

    /// `age` (years, as Health has it) adds Body Age; `lang` is the language the app shows.
    public init(_ s: Snapshot, updated: Int? = nil, age: Double? = nil, lang: Language? = nil) {
        day = s.day
        self.updated = updated
        self.lang = lang
        recovery = s.recovery.state
        let placed = s.recovery.state == .full || s.recovery.state == .partial
        recoveryLevel = placed ? s.recovery.level : nil
        recoveryPosition = placed ? s.recovery.value.map { min(max($0, -3), 3) } : nil
        sleep = s.sleep.state
        if let m = s.sleep.minutesAsleep, let t = s.sleep.typicalMinutes {
            sleepAgainstTypical = abs(m - t) < Today.typicalNearMinutes ? 0 : (m < t ? -1 : 1)
        } else {
            sleepAgainstTypical = nil
        }
        load = s.load.state
        loadLabel = s.load.label
        vitalsFlag = s.monitor.flag
        sleepMinutes = s.sleep.minutesAsleep
        typicalMinutes = s.sleep.typicalMinutes
        sleepOnset = s.sleep.minutesAsleep == nil ? nil : s.sleep.onset
        sleepWake = s.sleep.minutesAsleep == nil ? nil : s.sleep.wake
        loadWeek = s.load.week
        loadDays = s.load.recent
        let rows = Today.chipOrder.map { Trail.measure(Today.chip($0, s.recovery.readings[$0], .en), .en) }
            + [Trail.sleep(s.sleep, .en), Trail.load(s.load, .en)]
        marks = rows.map { Mark(kind: $0.kind, side: $0.side, dot: $0.dot, from: $0.bandFrom, to: $0.bandTo) }
        if let age, let h = Healthspan.healthAge(s.healthspan.assessment, age: age.rounded(.down)) {
            // Completed years, as the Healthspan page counts them.
            self.age = Int(age.rounded(.down))
            healthAge = h.value
            healthAgeLow = h.low
            healthAgeHigh = h.high
        }
    }

    /// The inline lock-screen line: "Toparlanma alışılmış · Uyku kısa" / "Recovery usual · Sleep short".
    public func line(_ lang: Language) -> String {
        let tr = lang == .tr
        var text = (tr ? "Toparlanma " : "Recovery ") + word(lang).lowercased()
        if let s = sleepAgainstTypical {
            text += " · " + (tr ? "Uyku " + ["kısa", "tipik", "uzun"][s + 1] : "Sleep " + ["short", "typical", "long"][s + 1])
        }
        return text
    }

    // MARK: - What the widgets write

    /// Recovery's word: "Alışılmış", "Kalibre oluyor", "Veri yok".
    public func word(_ lang: Language) -> String {
        switch recovery {
        case .noData: return Words.noData(lang)
        case .calibrating: return Words.calibrating(lang)
        case .partial, .full: return Words.level(recoveryLevel, lang)
        }
    }

    /// When the numbers are from, against `now` (wall-clock seconds): "bu sabah 06:58" / "this morning 06:58",
    /// "bugün 16:05" / "today 16:05", "dün 22:10" / "yesterday 22:10", else "7 Ara 22:10" / "Dec 7 22:10".
    public func updatedText(now: Int, _ lang: Language) -> String? {
        guard let u = updated else { return nil }
        let tr = lang == .tr, clock = Format.clock(u)
        let days = Self.dayNumber(now) - Self.dayNumber(u)
        switch days {
        case 0:
            let morning = ((u % 86_400) + 86_400) % 86_400 < 12 * 3600
            return morning ? (tr ? "bu sabah \(clock)" : "this morning \(clock)") : (tr ? "bugün \(clock)" : "today \(clock)")
        case 1:
            return tr ? "dün \(clock)" : "yesterday \(clock)"
        default:
            return "\(Format.dayMonth(u, lang)) \(clock)"
        }
    }

    /// Last night's sleep as the design writes it in widgets: "7:05".
    public var sleepText: String? { sleepMinutes.map { Format.hoursMinutes($0) } }

    /// "tipik 7:20 · alışılmış" / "typical 7:20 · usual"; short and long nights say so.
    public func sleepDetail(_ lang: Language) -> String? {
        guard let t = typicalMinutes else { return nil }
        let tr = lang == .tr
        var text = (tr ? "tipik " : "typical ") + Format.hoursMinutes(t)
        if let s = sleepAgainstTypical {
            text += " · " + (tr ? ["kısa", "alışılmış", "uzun"][s + 1] : ["short", "usual", "long"][s + 1])
        }
        return text
    }

    /// The 7-day load: "265".
    public func loadText(_ lang: Language) -> String? { loadWeek.map { Format.number($0, lang) } }

    /// "alışılmış hafta" / "usual week"; lighter and heavier weeks say so.
    public func loadDetail(_ lang: Language) -> String? {
        guard let l = loadLabel else { return nil }
        let tr = lang == .tr
        return tr ? ["hafif hafta", "alışılmış hafta", "ağır hafta"][l + 1] : ["light week", "usual week", "heavy week"][l + 1]
    }

    /// Under the 7 bars: the first day's short name and "bugün" / "today" (the update's day is today).
    public func loadDayLabels(_ lang: Language) -> (first: String, last: String)? {
        guard let u = updated else { return nil }
        let first = Format.weekdaysShort[lang]![Format.Day((Self.dayNumber(u) - 6) * 86_400).weekday]
        return (first, lang == .tr ? "bugün" : "today")
    }

    /// "21,3" with "Body Age", and "aralık 20,3–21,6" / "range 20.3–21.6".
    public func healthAgeText(_ lang: Language) -> (value: String, label: String, range: String?)? {
        guard let h = healthAge else { return nil }
        let tr = lang == .tr
        var range: String?
        if let lo = healthAgeLow, let hi = healthAgeHigh {
            range = (tr ? "aralık " : "range ") + Format.number(lo, decimals: 1, lang) + "–" + Format.number(hi, decimals: 1, lang)
        }
        return (Format.number(h, decimals: 1, lang), HealthspanPage.bodyAge, range)
    }

    /// On the ±4-year axis (in favor to the left), as shares of its width: the estimate and its range.
    public var healthAxis: (estimate: Double, low: Double, high: Double)? {
        guard let h = healthAge, let a = age else { return nil }
        func share(_ favor: Double) -> Double { min(max(0.5 - favor / 8, 0), 1) }
        let years = Double(a)
        return (share(years - h), share(years - (healthAgeLow ?? h)), share(years - (healthAgeHigh ?? h)))
    }

    /// The lock screen's second line: "Uyku 7:05 · Yük 265" / "Sleep 7:05 · Load 265".
    public func scoresLine(_ lang: Language) -> String? {
        let tr = lang == .tr
        var parts: [String] = []
        if let s = sleepText { parts.append((tr ? "Uyku " : "Sleep ") + s) }
        if let l = loadText(lang) { parts.append((tr ? "Yük " : "Load ") + l) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func dayNumber(_ t: Int) -> Int { t >= 0 ? t / 86_400 : (t - 86_399) / 86_400 }
}
