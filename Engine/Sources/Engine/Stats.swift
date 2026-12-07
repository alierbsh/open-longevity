/// Small numeric helpers that match NumPy's defaults, so results agree with the Python reference.
enum Stats {
    static func mean(_ x: [Double]) -> Double {
        x.reduce(0, +) / Double(x.count)
    }

    /// Sample standard deviation (ddof = 1); nil for fewer than two values.
    static func sd(_ x: [Double]) -> Double? {
        guard x.count > 1 else { return nil }
        let m = mean(x)
        let ss = x.reduce(0) { $0 + ($1 - m) * ($1 - m) }
        return (ss / Double(x.count - 1)).squareRoot()
    }

    /// NumPy's default ("linear") percentile of already sorted values, p in 0...100.
    static func percentile(sorted s: [Double], _ p: Double) -> Double {
        let rank = p / 100 * Double(s.count - 1)
        let i = Int(rank.rounded(.down))
        guard i + 1 < s.count else { return s[s.count - 1] }
        return s[i] + (s[i + 1] - s[i]) * (rank - Double(i))
    }
}

extension Stats {
    /// Median of the values (average of the two middle values for an even count).
    static func median(_ x: [Double]) -> Double? {
        guard !x.isEmpty else { return nil }
        let s = x.sorted()
        let m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// Non-missing values of `series` in rows lo..<hi, clamped to the series.
    static func window(_ series: [Double?], _ lo: Int, _ hi: Int) -> [Double] {
        let a = max(lo, 0), b = min(hi, series.count)
        guard b > a else { return [] }
        return series[a..<b].compactMap { $0 }.filter { $0.isFinite }
    }

    /// Python-style modulo for a positive divisor (result in 0..<m).
    static func mod(_ x: Double, _ m: Double) -> Double {
        let r = x.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }
}
