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

    let lang: Language
    private let reader = HealthReader()
    private var running = false
    private var lastSync: Date?
    /// Health wakes the app often; a full update at most this often unless something asks for one.
    static let minimumInterval: TimeInterval = 15 * 60

    private init() {
        // The language the app runs in: Turkish or English, as the phone (or its per-app setting) asks.
        lang = Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true ? .tr : .en
        source = Source(rawValue: UserDefaults.standard.string(forKey: "source") ?? "") ?? .demo
        profile = Profile(age: 30, female: false)
    }

    var tr: Bool { lang == .tr }

    func load() async {
        switch source {
        case .demo: await showDemo()
        case .health: await sync(force: true)
        }
    }

    func refresh() async {
        switch source {
        case .demo: await showDemo()
        case .health: await sync(force: false)
        }
    }

    func connectHealth() async {
        do {
            try await reader.requestAuthorization()
        } catch {
            status = .failed((error as NSError).localizedDescription)
            return
        }
        setSource(.health)
        await sync(force: true)
    }

    func useDemo() async {
        setSource(.demo)
        await showDemo()
    }

    private func setSource(_ s: Source) {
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
        let board = await Task.detached(priority: .userInitiated) { () -> Board in
            let s = SyntheticHealth(days: days, seed: 7, start: LocalTime.midnight(now) - (days - 1) * 86_400)
            let p = Pipeline(s.raw, age: 30, female: false)
            return Board(p, workouts: s.raw.workouts, firstDay: s.raw.firstDay, day: days - 1, updatedAt: LocalTime.seconds(now), lang)
        }.value
        profile = Profile(age: 30, female: false)
        self.board = board
    }

    // MARK: Health

    static var ledgerURL: URL { URL.documentsDirectory.appending(path: "ledger.json") }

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
            // Kept with complete protection, like Health: nothing to do while the phone is locked.
            guard UIApplication.shared.isProtectedDataAvailable else { return }
            // Unreadable after an update that changed its shape: built again from Health below.
            stored = try? Ledger.load(from: url)
        }
        do {
            var ledger: Ledger
            if let saved = stored {
                let today = LocalTime.day(now, firstDay: saved.firstDay, in: zone)
                if let next = try await LedgerSync.advance(saved, to: today, profile: profile, fetch: { days in
                    try await reader.raw(days, firstDay: saved.firstDay, count: today + 1)
                }) {
                    ledger = next
                } else {
                    status = .reading
                    ledger = try await LedgerSync.start(firstDay: saved.firstDay, today: today, profile: profile) { days in
                        try await reader.raw(days, firstDay: saved.firstDay, count: today + 1)
                    }
                }
            } else {
                status = .reading
                let firstDay = LocalTime.midnight(now, in: zone) - LedgerSync.historyDays * 86_400
                let today = LedgerSync.historyDays
                ledger = try await LedgerSync.start(firstDay: firstDay, today: today, profile: profile) { days in
                    try await reader.raw(days, firstDay: firstDay, count: today + 1)
                }
            }
            try ledger.save(to: url)
            let today = LocalTime.day(now, firstDay: ledger.firstDay, in: zone)
            let updated = LocalTime.seconds(now, in: zone)
            let done = ledger
            let board = await Task.detached(priority: .userInitiated) {
                Board(done, profile: profile, day: today, updatedAt: updated, lang)
            }.value
            self.board = board
            if let url = AppGroup.glanceURL {
                try? GlanceFile.write(board.glance, to: url)
                WidgetCenter.shared.reloadAllTimelines()
            }
            lastSync = now
            status = .idle
        } catch {
            status = .failed((error as NSError).localizedDescription)
        }
    }
}
