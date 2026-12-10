import Engine
import Presentation

/// What the screens show, worked out once per update in one language.
public struct Board: Sendable, Codable {
    public let day: Int
    public let today: Today
    public let healthspan: HealthspanPage
    public let trends: TrendsPage
    public let glance: Glance
    /// The first run's last page: how much history there was and which parts are ready.
    public let preparation: Preparation?
    /// The pages behind Today's cards.
    public let details: Details
    public let settings: SettingsPage

    /// `updatedAt` is the engine-clock time of the update; `shifts` the permutations behind Trends.
    /// `stages` and `night`: last night's sleep stages and heart rate, from the samples the last update read
    /// (the ledger keeps neither).
    public init(_ p: Pipeline, workouts: [RawData.WorkoutRecord], firstDay: Int, day: Int, updatedAt: Int?,
                stages: [Nights.Span]? = nil, night: Nights.Curve? = nil, shifts: Int = Effects.shifts, _ lang: Language) {
        let s = p.snapshot(on: day)
        self.day = day
        let todayStart = firstDay + day * 86_400
        today = Today(s, firstDay: firstDay, updatedAt: updatedAt,
                      workouts: workouts.filter { $0.end > todayStart && $0.start < todayStart + 86_400 }, stages: stages, lang)
        var page = HealthspanPage(s.healthspan, age: p.age, female: p.female, lang)
        page.addTrend(p, day: day, todayStart: todayStart, lang)
        healthspan = page
        trends = TrendsPage(Effects.compute(Effects.Inputs(p, workouts: workouts, firstDay: firstDay), end: day, shifts: shifts),
                            pipeline: p, day: day, monitor: s.monitor, todayStart: todayStart, lang)
        glance = Glance(s, updated: updatedAt, age: p.age, lang: lang)
        preparation = Preparation(p, firstDay: firstDay, day: day, historyDays: min(day + 1, LedgerSync.historyDays), lang)
        details = Details(p, snapshot: s, today: today, trends: trends, firstDay: firstDay, day: day, workouts: workouts,
                          stages: stages, night: night, updatedAt: updatedAt, lang)
        settings = SettingsPage(p, firstDay: firstDay, day: day, lang)
    }

    public init(_ ledger: Ledger, profile: Profile, day: Int, updatedAt: Int?, stages: [Nights.Span]? = nil,
                night: Nights.Curve? = nil, shifts: Int = Effects.shifts, _ lang: Language) {
        self.init(Pipeline(ledger, age: profile.age, female: profile.female), workouts: ledger.workouts, firstDay: ledger.firstDay,
                  day: day, updatedAt: updatedAt, stages: stages, night: night, shifts: shifts, lang)
    }
}
