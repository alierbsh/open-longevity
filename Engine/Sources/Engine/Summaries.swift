/// Night and day summaries: raw samples read once per night or waking day and reduced to a few
/// numbers with their counts. Scores and baselines work on these tables only.
public enum Summaries {
    /// ln RMSSD per bpm inside a night; HRV windows are moved to the night's own mean heart rate.
    public static let betaHR = -0.0542
    /// Sleeping heart rate: mean after dropping this share at each tail.
    public static let trim = 0.10

    public struct Night: Sendable, Codable, Equatable {
        public var hrCount: Int
        public var hrMean: Double?
        public var hrTrim: Double?
        public var hrvValid: Int
        public var lnNorm: Double?
        public var resp: Double?
        public var spo2: Double?
        public var wtemp: Double?
    }

    public struct Day: Sendable, Codable, Equatable {
        public var sedP10: Double?
        public var sedCount: Int?
        public var rhrApple: Double?
        public var steps: Double?
    }

    public static func trimmedMean(_ values: [Double]) -> Double {
        let h = values.sorted()
        let k = Int(trim * Double(h.count))
        return h.count - 2 * k >= 1 ? Stats.mean(Array(h[k..<(h.count - k)])) : Stats.mean(h)
    }

    /// Per calendar day; nil where there is no main night.
    public static func nights(_ raw: RawData, _ n: Nights.Result) -> [Night?] {
        let ts = raw.heartRate.map(\.time), bpm = raw.heartRate.map(\.bpm)
        let mids = raw.hrv.map { $0.start + Stats.floorDiv($0.end - $0.start, 2) }
        let resp = (raw.respiratory.map(\.time), raw.respiratory.map(\.value))
        let spo2 = (raw.spo2.map(\.time), raw.spo2.map(\.value))
        var wtemp: [Int: [Double]] = [:]
        for s in raw.wristTemperature {
            let label = Int(((Double(s.time - raw.firstDay) - n.boundary * 3600) / 86_400).rounded(.down)) + 1
            wtemp[label, default: []].append(s.value)
        }
        func mean(_ x: ArraySlice<Double>) -> Double? { x.isEmpty ? nil : Stats.mean(Array(x)) }
        return n.main.enumerated().map { day, episode in
            guard let e = episode else { return nil }
            let a = e.onset, b = e.wake
            let i0 = Search.sorted(ts, a), i1 = Search.sorted(ts, b, right: true)
            let h = Array(bpm[i0..<max(i0, i1)])
            let hrMean = h.isEmpty ? nil : Stats.mean(h)
            let j0 = Search.sorted(mids, a), j1 = Search.sorted(mids, b, right: true)
            let windows = raw.hrv[j0..<max(j0, j1)].filter { $0.lnRMSSD != nil }
            var lnNorm: Double?
            if let m = hrMean, !windows.isEmpty {
                let moved = windows.compactMap { w in w.hr.map { w.lnRMSSD! - betaHR * ($0 - m) } }
                lnNorm = moved.isEmpty ? nil : Stats.mean(moved)
            }
            func within(_ s: ([Int], [Double])) -> Double? {
                let k0 = Search.sorted(s.0, a), k1 = Search.sorted(s.0, b, right: true)
                return mean(s.1[k0..<max(k0, k1)])
            }
            return Night(hrCount: h.count, hrMean: hrMean, hrTrim: h.isEmpty ? nil : trimmedMean(h), hrvValid: windows.count,
                         lnNorm: lnNorm, resp: within(resp), spo2: within(spo2), wtemp: wtemp[day].map { Stats.mean($0) })
        }
    }

    /// Workout membership of each heart-rate sample (start and end inclusive).
    static func inWorkout(_ raw: RawData) -> [Bool] {
        let ts = raw.heartRate.map(\.time)
        var flags = [Bool](repeating: false, count: ts.count)
        for w in raw.workouts {
            let a = Search.sorted(ts, w.start), b = Search.sorted(ts, w.end, right: true)
            if b > a { for i in a..<b { flags[i] = true } }
        }
        return flags
    }

    /// Waking period of label day D: from night D's wake to night D+1's onset. Per calendar day;
    /// nil where there is no main night.
    public static func days(_ raw: RawData, _ n: Nights.Result) -> [Day?] {
        let ts = raw.heartRate.map(\.time)
        let inWorkout = inWorkout(raw)
        var rhr: [Int: [Double]] = [:]
        for s in raw.restingHeartRate { rhr[raw.day(of: s.time), default: []].append(s.value) }
        return n.main.enumerated().map { d, episode in
            guard episode != nil else { return nil }
            var row = Day(sedP10: nil, sedCount: nil, rhrApple: rhr[d].map { Stats.mean($0) },
                          steps: d < raw.dailySteps.count ? raw.dailySteps[d] : nil)
            guard let e = episode, let next = n.allMain[d + 1] else { return row }
            let i0 = Search.sorted(ts, e.wake, right: true), i1 = Search.sorted(ts, next.onset)
            var sed: [Double] = []
            if i1 > i0 {
                for i in i0..<i1 where raw.heartRate[i].motion == 1 && !inWorkout[i] { sed.append(raw.heartRate[i].bpm) }
            }
            row.sedCount = sed.count
            if !sed.isEmpty { row.sedP10 = Stats.percentile(sorted: sed.sorted(), 10) }
            return row
        }
    }
}
