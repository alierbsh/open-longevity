/// Health monitor v0: six nightly vitals, each against its own 28-night range. A day is flagged
/// when at least two vitals are out of range in their bad direction (2 spreads). Separately, a
/// drift value compares the last 28 days with the 90 days before them. Shown on screen only;
/// no notifications in v0.
public enum Monitor {
    public static let outZ = 2.0
    public static let minOut = 2
    public static let driftRecent = 28
    public static let driftRecentMin = 14
    public static let driftBefore = 90
    public static let driftBeforeMin = 45
    /// Drift (in spreads of the earlier period) from which a vital is described as drifting.
    public static let driftZ = 1.0

    public enum Vital: String, CaseIterable, Sendable, Codable, CodingKeyRepresentable {
        case sleepHR, resp, wtemp, spo2, hrv, dayRHR

        /// +1 when higher is worse, -1 when lower is worse.
        public var bad: Double {
            switch self {
            case .spo2, .hrv: return -1
            default: return 1
            }
        }
    }

    public enum Status: String, Sendable, Codable {
        case noData = "no_data"
        case partial
        case full
    }

    public struct Day: Sendable {
        public let z: [Vital: Double]
        public let out: [Vital: Bool]
        public let drift: [Vital: Double]
        public let vitals: Int
        public let outCount: Int?
        public let flag: Bool?
        public let status: Status
        /// Each vital's own range: center ± `outZ` spreads of its 28 nights.
        public var range: [Vital: ClosedRange<Double>] = [:]
    }

    /// `series` holds one value per day for each vital. For `.dayRHR` pass the daytime resting
    /// value of each day; the monitor reads yesterday's value on each night.
    public static func days(_ series: [Vital: [Double?]], count: Int, earliest: Int? = nil) -> [Day] {
        var values = series
        if let day = series[.dayRHR] { values[.dayRHR] = [nil] + day.dropLast() }
        var baselines: [Vital: [Baseline.Point]] = [:]
        for v in Vital.allCases {
            baselines[v] = Baseline.rolling(values[v] ?? Array(repeating: nil, count: count), spec: .init(window: 28), earliest: earliest)
        }
        return (0..<count).map { i in
            var z: [Vital: Double] = [:], out: [Vital: Bool] = [:], drift: [Vital: Double] = [:]
            var range: [Vital: ClosedRange<Double>] = [:]
            for v in Vital.allCases {
                let s = values[v] ?? []
                let b = baselines[v]![i]
                if b.state == .ready, let c = b.center, let sp = b.spread, sp.isFinite, sp >= 0 {
                    range[v] = (c - outZ * sp)...(c + outZ * sp)
                }
                if b.state == .ready, i < s.count, let x = s[i], let c = b.center, let sp = b.spread {
                    let zz = (x - c) / sp
                    if !zz.isNaN {
                        z[v] = zz
                        out[v] = v.bad * zz >= outZ
                    }
                }
                let before = Stats.window(s, i - driftRecent - driftBefore + 1, i - driftRecent + 1)
                let recent = Stats.window(s, i - driftRecent + 1, i + 1)
                if before.count >= driftBeforeMin, recent.count >= driftRecentMin, let sd = Stats.sd(before) {
                    let d = (Stats.mean(recent) - Stats.mean(before)) / sd
                    if !d.isNaN { drift[v] = d }
                }
            }
            let vitals = out.count
            let outCount: Int? = vitals > 0 ? out.values.filter { $0 }.count : nil
            let flag: Bool? = vitals >= 2 ? (outCount ?? 0) >= minOut : nil
            let status: Status = vitals == 0 ? .noData : (vitals < Vital.allCases.count ? .partial : .full)
            return Day(z: z, out: out, drift: drift, vitals: vitals, outCount: outCount, flag: flag, status: status, range: range)
        }
    }
}
