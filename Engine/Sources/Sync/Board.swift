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
    /// Today's hero: the last nights on the band of the usual range (nil on a board saved before it).
    public let trail: Trail?
    /// The Training tab's part that comes from Health (nil on a board saved before it).
    public let training: TrainingPage?

    /// `updatedAt` is the engine-clock time of the update; `shifts` the permutations behind Trends.
    /// `stages` and `night`: last night's sleep stages and heart rate, from the samples the last update read
    /// (the ledger keeps neither).
    /// `samples`: the samples the update read, for the evening before last night and today's load as it built up.
    public init(_ p: Pipeline, workouts: [RawData.WorkoutRecord], firstDay: Int, day: Int, updatedAt: Int?,
                stages: [Nights.Span]? = nil, night: Nights.Curve? = nil, samples: RawData? = nil, shifts: Int = Effects.shifts,
                _ lang: Language) {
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
        let nights = Trail(p, firstDay: firstDay, day: day, lang)
        var summary = Glance(s, updated: updatedAt, age: p.age, lang: lang)
        summary.trail = nights.nights.map(\.position)
        glance = summary
        preparation = Preparation(p, firstDay: firstDay, day: day, historyDays: min(day + 1, LedgerSync.historyDays), lang)
        details = Details(p, snapshot: s, today: today, trends: trends, firstDay: firstDay, day: day, workouts: workouts,
                          stages: stages, night: night, updatedAt: updatedAt, samples: samples, lang)
        settings = SettingsPage(p, firstDay: firstDay, day: day, lang)
        trail = nights
        training = TrainingPage(p, snapshot: s, trends: trends, workouts: workouts, firstDay: firstDay, day: day, lang)
    }

    /// What the widgets and the watch read. With `numbers` (the person's choice in Settings) each row also carries
    /// its value as Today writes it; without, its place and its side only.
    public func glance(numbers: Bool) -> Glance {
        guard numbers, let rows = trail?.nights.last?.measures else { return glance }
        return glance.numbered(rows)
    }

    public init(_ ledger: Ledger, profile: Profile, day: Int, updatedAt: Int?, stages: [Nights.Span]? = nil,
                night: Nights.Curve? = nil, shifts: Int = Effects.shifts, _ lang: Language) {
        self.init(Pipeline(ledger, age: profile.age, female: profile.female), workouts: ledger.workouts, firstDay: ledger.firstDay,
                  day: day, updatedAt: updatedAt, stages: stages, night: night, shifts: shifts, lang)
    }
}

/// What pages of earlier days are built from: the pipeline of the last update and its workouts.
public struct History: Sendable {
    public let pipeline: Pipeline
    public let workouts: [RawData.WorkoutRecord]
    public let firstDay: Int
    /// The board's day: the newest day there is.
    public let today: Int

    public init(_ pipeline: Pipeline, workouts: [RawData.WorkoutRecord], firstDay: Int, today: Int) {
        self.pipeline = pipeline
        self.workouts = workouts
        self.firstDay = firstDay
        self.today = today
    }

    public init(_ ledger: Ledger, profile: Profile, today: Int) {
        self.init(Pipeline(ledger, age: profile.age, female: profile.female), workouts: ledger.workouts, firstDay: ledger.firstDay,
                  today: today)
    }

    /// The oldest day a page can show: the first with a night or a day record.
    public var earliest: Int {
        let nights = pipeline.nights.main.firstIndex { $0 != nil } ?? today
        return max(0, min(nights, today))
    }

    /// An earlier day's Today and the pages behind its cards. `stages` and `night` come from samples read for that night.
    public func page(_ day: Int, stages: [Nights.Span]? = nil, night: Nights.Curve? = nil, samples: RawData? = nil,
                     _ lang: Language) -> DayPage {
        DayPage(pipeline, workouts: workouts, firstDay: firstDay, day: day, daysAgo: today - day, stages: stages, night: night,
                samples: samples, lang)
    }

    /// The main sleep of a day's night, to read its stages and heart rate.
    public func night(of day: Int) -> Nights.Episode? {
        day >= 0 && day < pipeline.nights.main.count ? pipeline.nights.main[day] : nil
    }
}

/// An earlier day, opened from the day pill: its Today and the pages behind the cards.
public struct DayPage: Sendable {
    public let day: Int
    public let today: Today
    public let details: Details

    public init(_ p: Pipeline, workouts: [RawData.WorkoutRecord], firstDay: Int, day: Int, daysAgo: Int,
                stages: [Nights.Span]? = nil, night: Nights.Curve? = nil, samples: RawData? = nil, _ lang: Language) {
        let s = p.snapshot(on: day, direction: false)
        let start = firstDay + day * 86_400
        self.day = day
        today = Today(s, firstDay: firstDay, updatedAt: nil,
                      workouts: workouts.filter { $0.end > start && $0.start < start + 86_400 }, stages: stages, daysAgo: daysAgo, lang)
        let trends = TrendsPage([], pipeline: p, day: day, monitor: s.monitor, todayStart: start, lang)
        details = Details(p, snapshot: s, today: today, trends: trends, firstDay: firstDay, day: day, workouts: workouts,
                          stages: stages, night: night, updatedAt: nil, daysAgo: daysAgo, samples: samples, lang)
    }
}
