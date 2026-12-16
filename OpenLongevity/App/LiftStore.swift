import Engine
import Foundation
import UIKit

/// The lifting log on the phone. It is the person's own writing and cannot be worked out again from Health, so
/// unlike the ledger it stays in the phone's backup. Readable only while the phone is unlocked, like the rest.
@MainActor
final class LiftStore: ObservableObject {
    static let shared = LiftStore()

    @Published private(set) var log = LiftLog()
    /// The file has been read (or there was none): only then is anything written back.
    @Published private(set) var ready = false
    /// The file could not be understood and was set aside under another name, not written over.
    @Published private(set) var setAside = false
    /// The last change could not be saved.
    @Published private(set) var notSaved = false
    /// The README's pictures: a sample log, never saved.
    private var sample = false

    static var url: URL { URL.documentsDirectory.appending(path: "lifts.json") }

    private init() {}

    /// Reads the log once; again later if the phone was locked or the file could not be opened.
    func load() {
        guard !ready, !sample, !ScreenshotMode.on else { return }
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        let url = Self.url
        guard FileManager.default.fileExists(atPath: url.path) else {
            ready = true
            return
        }
        // Not opened at all: nothing is concluded, the next call tries again.
        guard let data = try? Data(contentsOf: url) else { return }
        if let read = try? JSONDecoder().decode(LiftLog.self, from: data) {
            log = read.repaired
            ready = true
        } else {
            // Damaged, or written by a newer version: kept under another name. Moving is all that is done to it.
            let aside = URL.documentsDirectory.appending(path: "lifts-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            guard (try? FileManager.default.moveItem(at: url, to: aside)) != nil else { return }
            setAside = true
            ready = true
        }
    }

    func show(sample: LiftLog) {
        self.sample = true
        log = sample
        ready = true
    }

    /// Changes the log and saves it.
    func update(_ change: (inout LiftLog) -> Void) {
        guard ready else { return }
        var next = log
        change(&next)
        guard next != log else { return }
        log = next
        guard !sample else { return }
        do {
            try next.save(to: Self.url)
            notSaved = false
        } catch {
            notSaved = true
        }
    }

    /// The lift of that name, made (or given its new range) and saved.
    func lift(named name: String, low: Int, high: Int, sets: Int, step: Double) -> LiftLog.Lift? {
        var made: LiftLog.Lift?
        update { made = $0.lift(named: name, low: low, high: high, sets: sets, step: step) }
        // Unchanged log: the lift was already there as asked.
        return made ?? log.lifts.first { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    }
}
