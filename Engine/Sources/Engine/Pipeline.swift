import Foundation

/// Every module from raw streams in one pass, in the order of the Python reference engine:
/// nights and day summaries, Recovery, Sleep, the waking day with Load, the Health monitor and
/// Healthspan's daily inputs. Missing streams never fail: they show up as data states.
public struct Pipeline: Sendable {
    public let age: Double
    public let female: Bool
    public let nights: Nights.Result
    public let nightTable: [Summaries.Night?]
    public let dayTable: [Summaries.Day?]
    public let recovery: [Recovery.Day]
    public let sleep: [Sleep.Day]
    /// Resting anchor, Load, daytime resting value, strip and evening context.
    public let daytime: Daytime.Result
    public let monitor: [Monitor.Day]
    public let healthspanDaily: [Healthspan.DailyInputs]

    /// `earliest` is the first day the person authorised (baselines do not reach before it).
    public init(_ raw: RawData, age: Double, female: Bool, earliest: Int? = nil) {
        self.age = age
        self.female = female
        let n = Nights.build(raw)
        nights = n
        let nt = Summaries.nights(raw, n), dt = Summaries.days(raw, n)
        nightTable = nt
        dayTable = dt
        recovery = Recovery.days(nt.map { t in
            Recovery.Night(sleepHR: t?.hrTrim, resp: t?.resp, wtemp: t?.wtemp, lnRMSSD: t?.lnNorm, hrvWindows: t?.hrvValid ?? 0)
        }, earliest: earliest)
        sleep = Sleep.days(n.main.indices.map { d in
            guard let e = n.main[d] else { return Sleep.Night(onset: nil, wake: nil, tst: nil, tst24: n.tst24[d], awake: nil, span: nil) }
            return Sleep.Night(onset: e.onset, wake: e.wake, tst: e.tst, tst24: n.tst24[d], awake: e.awake, span: e.span)
        }, firstDay: raw.firstDay, boundaryHour: n.boundary, extra: n.extra.map { Sleep.Episode(onset: $0.onset, wake: $0.wake) })
        let day = Daytime.compute(raw, nights: n, nightTable: nt, dayTable: dt, age: age, female: female, earliest: earliest)
        daytime = day
        monitor = Monitor.days([.sleepHR: nt.map { $0?.hrTrim }, .resp: nt.map { $0?.resp }, .wtemp: nt.map { $0?.wtemp },
                                .spo2: nt.map { $0?.spo2 }, .hrv: nt.map { $0?.lnNorm }, .dayRHR: day.dayRHR],
                               count: raw.days, earliest: earliest)
        healthspanDaily = Healthspan.daily(raw, nights: n, anchor: day.anchor, hrMax: day.hrMax, dayRHR: day.dayRHR)
    }

    /// Healthspan on a given day (computed on demand: the screen updates it once a week).
    public func healthspan(on day: Int, direction: Bool = true) -> Healthspan.Reading {
        precondition(healthspanDaily.indices.contains(day), "day \(day) is outside the pipeline's days")
        return Healthspan.reading(healthspanDaily, end: day, age: age, female: female, direction: direction)
    }
}
