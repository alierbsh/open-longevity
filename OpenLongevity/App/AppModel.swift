import Engine
import Foundation
import Presentation
import SwiftUI
import Sync
import SyntheticHealth
import UIKit
import WidgetKit

/// What the screens show and where it comes from: Health, or a synthetic person until Health is connected.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    enum Source: String { case demo, health }

    enum Status: Equatable {
        case idle
        case reading
        case failed(String)
    }

    @Published private(set) var board: Board?
    @Published private(set) var status: Status = .idle
    @Published private(set) var source: Source
    @Published private(set) var profile: Profile
    /// Share of the first read done (0...1) while it runs.
    @Published private(set) var progress: Double?
    /// The first run's pages have been seen (or Health was connected before they existed).
    @Published private(set) var onboarded: Bool
    /// The day Today and its pages show (nil: the newest, the board's) and that day's page.
    @Published private(set) var shownDay: Int?
    @Published private(set) var dayPage: DayPage?
    /// Sakin görünüm: words in front on Today, the numbers on the pages behind the cards.
    @Published var calm: Bool { didSet { UserDefaults.standard.set(calm, forKey: "calm") } }
    /// Numbers on widgets: whether widgets and the watch also show the night's measures as numbers. What they read
    /// can be read while the phone is locked, so the person decides; off to begin with.
    @Published var widgetNumbers: Bool {
        didSet {
            UserDefaults.standard.set(widgetNumbers, forKey: "widgetNumbers")
            publishGlance()
        }
    }
    /// What earlier days are built from: the last update's pipeline (and the sample person's samples).
    private var history: History?
    private var demoRaw: RawData?
    private var pages: [Int: DayPage] = [:]
    private var pageTask: Task<Void, Never>?

    let lang: Language
    private let reader = HealthReader()
    private var running = false
    private var lastSync: Date?
    /// Health wakes the app often; a full update at most this often unless something asks for one.
    static let minimumInterval: TimeInterval = 15 * 60

    private init() {
        // The language the app runs in: Turkish or English, as the phone (or its per-app setting) asks.
        lang = Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true ? .tr : .en
        let saved = Source(rawValue: UserDefaults.standard.string(forKey: "source") ?? "") ?? .demo
        // The README's pictures: sample data only, straight to the screen asked for.
        source = ScreenshotMode.on ? .demo : saved
        profile = Profile(age: 30, female: false)
        onboarded = UserDefaults.standard.bool(forKey: "onboarded") || saved == .health || ScreenshotMode.on
        calm = ScreenshotMode.on ? ScreenshotMode.screen == "calm" : UserDefaults.standard.bool(forKey: "calm")
        widgetNumbers = ScreenshotMode.on ? ScreenshotMode.numbers : UserDefaults.standard.bool(forKey: "widgetNumbers")
    }

    /// Writes what the widgets and the watch read, with the measures' numbers if the person asked for them.
    private func publishGlance() {
        guard let board, let url = AppGroup.glanceURL else { return }
        try? GlanceFile.write(board.glance(numbers: widgetNumbers), to: url)
        WidgetCenter.shared.reloadAllTimelines()
        WatchLink.shared.sendLatest()
    }

    // MARK: earlier days

    var shownToday: Today? { shownDay == nil ? board?.today : (dayPage?.today ?? board?.today) }
    var shownDetails: Details? { shownDay == nil ? board?.details : (dayPage?.details ?? board?.details) }
    var canGoBack: Bool { history.map { (shownDay ?? $0.today) > $0.earliest } ?? false }
    var canGoForward: Bool { shownDay != nil }

    func step(_ days: Int) {
        guard let h = history else { return }
        showDay((shownDay ?? h.today) + days)
    }

    /// Opens an earlier day from the day pill; the newest day (or nil) is the board again.
    func showDay(_ day: Int?) {
        pageTask?.cancel()
        guard let h = history, let day, day < h.today else {
            shownDay = nil
            dayPage = nil
            return
        }
        let d = max(day, h.earliest)
        shownDay = d
        if let cached = pages[d] {
            dayPage = cached
            return
        }
        let lang = lang
        pageTask = Task {
            let page = await Task.detached(priority: .userInitiated) { h.page(d, lang) }.value
            guard !Task.isCancelled, shownDay == d else { return }
            dayPage = page
            pages[d] = page
            // Then with the night's stages and heart rate, from samples read for that night alone.
            guard let e = h.night(of: d), let raw = await nightSamples(d, history: h) else { return }
            let full = await Task.detached(priority: .userInitiated) {
                h.page(d, stages: Nights.stages(raw, of: e), night: Nights.curve(raw, of: e), samples: raw, lang)
            }.value
            guard !Task.isCancelled, history?.today == h.today else { return }
            pages[d] = full
            if shownDay == d { dayPage = full }
        }
    }

    /// One night's samples: the sample person's, or Health's for that night alone.
    private func nightSamples(_ d: Int, history h: History) async -> RawData? {
        switch source {
        case .demo:
            return demoRaw
        case .health:
            guard UIApplication.shared.isProtectedDataAvailable else { return nil }
            let reader = reader
            return try? await reader.raw(max(d - 1, 0)...d, firstDay: h.firstDay, count: h.today + 1)
        }
    }

    /// A workout's heart rate, reading by reading: the sample person's, or Health's for that workout alone.
    func heartRate(of w: RawData.WorkoutRecord) async -> [RawData.HeartRate] {
        switch source {
        case .demo:
            guard let raw = demoRaw else { return [] }
            return await Task.detached(priority: .userInitiated) { raw.heartRate.filter { $0.time >= w.start && $0.time <= w.end } }.value
        case .health:
            guard UIApplication.shared.isProtectedDataAvailable else { return [] }
            let reader = reader
            return (try? await reader.heartRate(from: w.start, to: w.end)) ?? []
        }
    }

    /// A new update: earlier days are built from it, the day on screen again.
    private func setHistory(_ h: History?) {
        history = h
        pages = [:]
        if let d = shownDay, let h, d < h.today {
            showDay(d)
        } else {
            showDay(nil)
        }
    }

    func finishOnboarding() {
        onboarded = true
        UserDefaults.standard.set(true, forKey: "onboarded")
    }

    /// From Settings: the first-run pages once more.
    func showOnboarding() {
        onboarded = false
        UserDefaults.standard.set(false, forKey: "onboarded")
    }

    var tr: Bool { lang == .tr }

    func load() async {
        switch source {
        case .demo: await showDemo()
        case .health:
            // The last update's screens at once; fresh ones once Health has been read.
            if board == nil, UIApplication.shared.isProtectedDataAvailable, let saved = Self.savedBoard() { board = saved }
            await sync(force: true)
        }
    }

    func refresh() async {
        switch source {
        case .demo: await showDemo()
        case .health: await sync(force: false)
        }
    }

    func connectHealth() async {
        guard await authorizeHealth() else { return }
        await useHealth()
    }

    /// Asks for read access; false, with the reason in `status`, when the request failed.
    func authorizeHealth() async -> Bool {
        do {
            try await reader.requestAuthorization()
            if case .failed = status { status = .idle }
            return true
        } catch {
            status = .failed((error as NSError).localizedDescription)
            return false
        }
    }

    /// Health from now on: the first read of the history, or an update of the ledger already on the phone.
    func useHealth() async {
        setSource(.health)
        // No sample numbers on screen while the first read runs: they would look like the person's own.
        if !FileManager.default.fileExists(atPath: Self.ledgerURL.path) {
            board = nil
            setHistory(nil)
        }
        await sync(force: true)
    }

    func useDemo() async {
        setSource(.demo)
        await showDemo()
    }

    private func setSource(_ s: Source) {
        if s != source {
            // Day numbers belong to one history: back to the newest day.
            shownDay = nil
            setHistory(nil)
            demoRaw = nil
        }
        source = s
        UserDefaults.standard.set(s.rawValue, forKey: "source")
    }

    /// From a background wake: only while Health can be read.
    func backgroundSync() async {
        guard source == .health, UIApplication.shared.isProtectedDataAvailable else { return }
        await sync(force: false)
    }

    // MARK: demo

    func showDemo() async {
        let now = Date(), lang = lang
        let days = 200
        let (board, history, raw) = await Task.detached(priority: .userInitiated) { () -> (Board, History, RawData) in
            // Built the way Health's data is: a ledger, whose last day (today) is still going.
            let raw = SyntheticHealth(days: days, seed: 7, start: LocalTime.midnight(now) - (days - 1) * 86_400).raw
            var ledger = Ledger(firstDay: raw.firstDay, sleep: raw.sleep, age: 30)
            ledger.advance(to: days - 1, age: 30, female: false) { raw.slice($0, count: days) }
            let main = ledger.nights[days - 1]?.main
            let history = History(ledger, profile: Profile(age: 30, female: false), today: days - 1)
            let board = Board(history.pipeline, workouts: ledger.workouts, firstDay: ledger.firstDay, day: days - 1,
                              updatedAt: LocalTime.seconds(now), stages: main.map { Nights.stages(raw, of: $0) },
                              night: main.flatMap { Nights.curve(raw, of: $0) }, samples: raw, lang)
            return (board, history, raw)
        }.value
        profile = Profile(age: 30, female: false)
        demoRaw = raw
        // The README's pictures: a sample lifting log on the sample person's strength workouts. Never saved.
        if ScreenshotMode.on {
            LiftStore.shared.show(sample: LiftLog.sample(workouts: raw.workouts, days: tr ? ["İtiş", "Çekiş", "Bacak"] : ["Push", "Pull", "Legs"]))
        }
        self.board = board
        setHistory(history)
    }

    // MARK: Health

    static var ledgerURL: URL { URL.documentsDirectory.appending(path: "ledger.json") }
    static var boardURL: URL { URL.documentsDirectory.appending(path: "board.json") }

    private static func savedBoard() -> Board? {
        guard let data = try? Data(contentsOf: boardURL) else { return nil }
        return try? JSONDecoder().decode(Board.self, from: data)
    }

    func sync(force: Bool) async {
        guard source == .health, !running else { return }
        if !force, let last = lastSync, Date().timeIntervalSince(last) < Self.minimumInterval { return }
        running = true
        defer { running = false }
        let now = Date(), zone = TimeZone.current, lang = lang
        let health = reader.profile(now: now)
        let profile = Profile(age: health.age ?? 30, female: health.female ?? false)
        self.profile = profile
        let reader = reader
        let url = Self.ledgerURL
        var stored: Ledger?
        if FileManager.default.fileExists(atPath: url.path) {
            // The ledger has complete protection, like Health: nothing to do while the phone is locked.
            guard UIApplication.shared.isProtectedDataAvailable else { return }
            // Unreadable after an update that changed its shape: built again from Health below.
            stored = try? Ledger.load(from: url)
            // A clock that now says a day before the ledger's first day: built again from Health below, too.
            if let s = stored, !LedgerSync.usable(s, today: LocalTime.day(now, firstDay: s.firstDay, in: zone)) { stored = nil }
        }
        // The samples the update reads: last night's stages come from them (the ledger keeps no samples).
        var latest: RawData?
        do {
            var ledger: Ledger
            if let saved = stored {
                let today = LocalTime.day(now, firstDay: saved.firstDay, in: zone)
                if let next = try await LedgerSync.advance(saved, to: today, profile: profile, fetch: { days in
                    let r = try await reader.raw(days, firstDay: saved.firstDay, count: today + 1)
                    latest = r
                    return r
                }) {
                    ledger = next
                } else {
                    status = .reading
                    progress = 0
                    ledger = try await LedgerSync.start(firstDay: saved.firstDay, today: today, profile: profile) { days in
                        let r = try await reader.raw(days, firstDay: saved.firstDay, count: today + 1, progress: Self.report)
                        latest = r
                        return r
                    }
                }
            } else {
                status = .reading
                progress = 0
                let firstDay = LocalTime.midnight(now, in: zone) - LedgerSync.historyDays * 86_400
                let today = LedgerSync.historyDays
                ledger = try await LedgerSync.start(firstDay: firstDay, today: today, profile: profile) { days in
                    let r = try await reader.raw(days, firstDay: firstDay, count: today + 1, progress: Self.report)
                    latest = r
                    return r
                }
            }
            progress = nil
            try ledger.save(to: url)
            // Complete protection, like Health itself: unreadable while the phone is locked.
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
            url.excludeFromBackup()
            let today = LocalTime.day(now, firstDay: ledger.firstDay, in: zone)
            let updated = LocalTime.seconds(now, in: zone)
            let done = ledger
            let main = today < ledger.nights.count ? ledger.nights[today]?.main : nil
            let stages = main.flatMap { e in latest.map { Nights.stages($0, of: e) } }
            let night = main.flatMap { e in latest.flatMap { Nights.curve($0, of: e) } }
            let samples = latest
            let (board, history) = await Task.detached(priority: .userInitiated) { () -> (Board, History) in
                let history = History(done, profile: profile, today: today)
                let board = Board(history.pipeline, workouts: done.workouts, firstDay: done.firstDay, day: today, updatedAt: updated,
                                  stages: stages, night: night, samples: samples, lang)
                return (board, history)
            }.value
            self.board = board
            setHistory(history)
            if let data = try? JSONEncoder().encode(board) {
                try? data.write(to: Self.boardURL, options: [.atomic, .completeFileProtection])
                Self.boardURL.excludeFromBackup()
            }
            publishGlance()
            lastSync = now
            status = .idle
        } catch {
            progress = nil
            status = .failed((error as NSError).localizedDescription)
        }
    }

    /// Hands the reader's progress to the screens.
    nonisolated static let report: @Sendable (Double) -> Void = { share in
        Task { @MainActor in
            if AppModel.shared.progress != nil { AppModel.shared.progress = share }
        }
    }
}
