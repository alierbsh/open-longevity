import Engine

/// What widgets and the watch read: words and positions only, no measured values (research/10,
/// decision 11). Small enough to write after every update, readable while the phone is locked.
public struct Glance: Sendable, Codable, Equatable {
    public let day: Int
    /// Wall-clock time of the update.
    public let updated: Int?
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

    public init(_ s: Snapshot, updated: Int? = nil) {
        day = s.day
        self.updated = updated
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
    }

    /// The inline lock-screen line: "Toparlanma alışılmış · Uyku kısa" / "Recovery usual · Sleep short".
    public func line(_ lang: Language) -> String {
        let tr = lang == .tr
        let r: String
        switch recovery {
        case .noData: r = Words.noData(lang).lowercased()
        case .calibrating: r = tr ? "kalibre oluyor" : "calibrating"
        case .partial, .full: r = Words.level(recoveryLevel, lang).lowercased()
        }
        var text = (tr ? "Toparlanma " : "Recovery ") + r
        if let s = sleepAgainstTypical {
            text += " · " + (tr ? "Uyku " + ["kısa", "tipik", "uzun"][s + 1] : "Sleep " + ["short", "typical", "long"][s + 1])
        }
        return text
    }
}
