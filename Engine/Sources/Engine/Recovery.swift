/// Recovery v0. Four inputs from the main sleep, each placed in the person's own range:
/// sleeping heart rate, respiratory rate and wrist temperature (higher = worse) and HRV
/// (ln RMSSD pooled over the shortest trailing span of 1-7 nights with enough windows).
/// The composite is the reliability-weighted mean of the sign-aligned positions, rescaled to
/// unit spread with a prior correlation matrix. Positive = better than usual.
public enum Recovery {
    /// Per-window reliability coefficient of ln RMSSD.
    public static let rho = 0.07
    public static let windowsTarget = 21.0
    public static let windowsMin = 5.0
    public static let spanMax = 7
    /// Share of night-to-night HRV variance that persists over weeks.
    public static let slow = 0.2
    public static let baselineWindow = 28
    public static let zClip = 4.0

    public enum Input: String, CaseIterable, Sendable, Codable, CodingKeyRepresentable {
        case sleepHR, resp, wtemp, hrv

        var sign: Double { self == .hrv ? 1 : -1 }
    }

    public enum InputState: String, Sendable, Codable {
        case noData = "no_data"
        case noBaseline = "no_baseline"
        case calibrating
        case ready
    }

    public enum Status: String, Sendable, Codable {
        case noData = "no_data"
        case calibrating
        case partial
        case full
    }

    public struct Night: Sendable {
        public var sleepHR: Double?
        public var resp: Double?
        public var wtemp: Double?
        public var lnRMSSD: Double?
        public var hrvWindows: Int

        public init(sleepHR: Double?, resp: Double?, wtemp: Double?, lnRMSSD: Double?, hrvWindows: Int) {
            self.sleepHR = sleepHR
            self.resp = resp
            self.wtemp = wtemp
            self.lnRMSSD = lnRMSSD
            self.hrvWindows = hrvWindows
        }
    }

    public struct PooledHRV: Sendable {
        public let value: Double?
        public let windows: Double
        public let nights: Int
    }

    public struct Day: Sendable {
        public let z: [Input: Double]
        /// Tonight's value of each input (HRV: the pooled ln RMSSD).
        public let values: [Input: Double]
        /// The usual range: center ± one spread (HRV: the spread of the pooled value).
        public let usual: [Input: ClosedRange<Double>]
        public let state: [Input: InputState]
        public let n: [Input: Int]
        public let hrv: PooledHRV
        public let composite: Double?
        public let inputs: Int
        public let level: Int?
        public let status: Status
    }

    public static func reliability(windows k: Double) -> Double {
        k * rho / (1 + (k - 1) * rho)
    }

    static func priorCorrelation(_ a: Input, _ b: Input) -> Double {
        if a == b { return 1 }
        switch Set([a, b]) {
        case [.sleepHR, .resp]: return 0.35
        case [.sleepHR, .wtemp]: return 0.30
        case [.resp, .wtemp]: return 0.15
        case [.sleepHR, .hrv]: return 0.65
        case [.resp, .hrv]: return 0.20
        case [.wtemp, .hrv]: return 0.30
        default: return 0
        }
    }

    static func baseWeight(_ input: Input, hrvWindows: Double) -> Double {
        switch input {
        case .sleepHR: return 1.0
        case .resp: return 0.9
        case .wtemp: return 0.8
        case .hrv: return reliability(windows: hrvWindows)
        }
    }

    /// HRV pooled over the shortest trailing span of nights holding at least `windowsTarget`
    /// valid windows; no HRV tonight means no HRV input today.
    /// Note: at the very start of history the reported span counts one night more than exists
    /// (kept for parity with the Python reference; the position is not shown that early).
    public static func pooledHRV(_ nights: [Night]) -> [PooledHRV] {
        let v = nights.map { $0.lnRMSSD ?? .nan }
        let k = nights.map { Double($0.hrvWindows) }
        return nights.indices.map { i in
            var sum = 0.0, count = 0.0, j = 0, step = 0
            while step < spanMax {
                j = step
                if i - step < 0 { break }
                if v[i - step].isFinite && k[i - step] > 0 {
                    sum += v[i - step] * k[i - step]
                    count += k[i - step]
                }
                if step == 0 && count == 0 { break }
                if count >= windowsTarget { break }
                step += 1
            }
            guard count >= windowsMin else { return PooledHRV(value: nil, windows: 0, nights: 0) }
            return PooledHRV(value: sum / count, windows: count, nights: j + 1)
        }
    }

    static func clip(_ x: Double) -> Double? {
        x.isNaN ? nil : min(max(x, -zClip), zClip)
    }

    public static func level(_ c: Double?, inner: Double = 1, outer: Double = 2) -> Int? {
        guard let c else { return nil }
        let a = abs(c)
        let magnitude = a < inner ? 0 : (a < outer ? 1 : 2)
        return c > 0 ? magnitude : (c < 0 ? -magnitude : 0)
    }

    /// Recovery for every day of a daily night table. `earliest` is the first authorised day.
    public static func days(_ nights: [Night], earliest: Int? = nil) -> [Day] {
        let pooled = pooledHRV(nights)
        let series: [Input: [Double?]] = [
            .sleepHR: nights.map(\.sleepHR), .resp: nights.map(\.resp),
            .wtemp: nights.map(\.wtemp), .hrv: nights.map(\.lnRMSSD)
        ]
        var baselines: [Input: [Baseline.Point]] = [:]
        for input in Input.allCases {
            baselines[input] = Baseline.rolling(series[input]!, spec: .init(window: baselineWindow), earliest: earliest)
        }
        return nights.indices.map { i in
            var z: [Input: Double] = [:], state: [Input: InputState] = [:], n: [Input: Int] = [:]
            var values: [Input: Double] = [:], usual: [Input: ClosedRange<Double>] = [:]
            for input in Input.allCases {
                let b = baselines[input]![i]
                n[input] = b.n
                let value = input == .hrv ? pooled[i].value : series[input]![i]
                values[input] = value
                state[input] = value == nil ? .noData : InputState(rawValue: b.state.rawValue)!
                guard b.state != .noBaseline, let v = value, let center = b.center, let spread = b.spread else { continue }
                var scale = spread
                if input == .hrv {
                    guard pooled[i].nights > 0 else { continue }
                    scale = spread * (slow + (1 - slow) / Double(pooled[i].nights)).squareRoot()
                }
                if scale.isFinite && scale >= 0 { usual[input] = (center - scale)...(center + scale) }
                z[input] = clip((v - center) / scale)
            }
            var weight: [Input: Double] = [:]
            for input in Input.allCases {
                weight[input] = z[input] == nil ? 0 : baseWeight(input, hrvWindows: pooled[i].windows)
            }
            var numerator = 0.0, variance = 0.0
            for a in Input.allCases {
                numerator += (z[a].map { $0 * a.sign } ?? 0) * weight[a]!
                for b in Input.allCases { variance += weight[a]! * weight[b]! * priorCorrelation(a, b) }
            }
            let inputs = weight.values.filter { $0 > 0 }.count
            let composite = (variance > 0 && z[.sleepHR] != nil) ? numerator / variance.squareRoot() : nil
            let status: Status = nights[i].sleepHR == nil ? .noData
                : (state[.sleepHR] != .ready ? .calibrating : (inputs < 4 ? .partial : .full))
            return Day(z: z, values: values, usual: usual, state: state, n: n, hrv: pooled[i], composite: composite, inputs: inputs,
                       level: level(composite), status: status)
        }
    }
}
