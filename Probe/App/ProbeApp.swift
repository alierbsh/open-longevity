import Charts
import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    // Background deliveries relaunch the app; observers must be registered on every launch.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        BackgroundLog.shared.start()
        return true
    }
}

@main
struct ProbeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @StateObject private var probes = Probes()
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section("1 · Permissions") {
                    Button("Request Health access") { Task { await probes.requestAccess() } }
                    Text(probes.authText).font(.footnote).foregroundStyle(.secondary)
                }
                Section("2 · Heart rate inside workouts") {
                    Button("Measure") { Task { await probes.runWorkoutDensity() } }
                    ForEach(probes.workouts) { w in
                        Text("\(w.ageDays) d ago · \(w.kind) · \(w.minutes) min · \(w.points) points · gap \(w.medianGap.map { String(format: "%.0f s", $0) } ?? "–")")
                            .font(.footnote)
                    }
                }
                Section("3 · HRV and beat-to-beat series") {
                    Button("Measure last 7 days") { Task { await probes.runBeatMatch() } }
                    if let b = probes.beats {
                        Text("HRV \(b.hrvSamples) · with series \(b.matched) · median beats \(b.medianBeats) · with gaps \(b.withGaps)")
                            .font(.footnote)
                    }
                }
                Section("4 · Background delivery") {
                    Text("\(probes.wakes.count) wakes logged").font(.footnote)
                    ForEach(Array(probes.wakes.suffix(8).reversed())) { e in
                        Text("\(e.time.formatted(date: .omitted, time: .shortened)) · \(e.type) · \(e.locked ? "locked" : "unlocked")\(e.errorCode.map { " · error \($0)" } ?? "")")
                            .font(.footnote)
                    }
                    Button("Clear log", role: .destructive) {
                        BackgroundLog.shared.clear()
                        probes.refreshLogs()
                    }
                }
                Section("5 · Widget reads") {
                    Text("\(probes.widgetReads.count) reads · \(probes.widgetReads.filter(\.ok).count) ok").font(.footnote)
                    ForEach(Array(probes.widgetReads.suffix(6).reversed())) { r in
                        Text("\(r.time.formatted(date: .omitted, time: .shortened)) · \(r.ok ? "ok" : "error \(r.errorCode ?? -1)")")
                            .font(.footnote)
                    }
                }
                Section("6 · Chart check (steps, 7 days)") {
                    Button("Load") { Task { await probes.runSteps() } }
                    Chart(probes.steps) { day in
                        BarMark(x: .value("Day", day.day, unit: .day), y: .value("Steps", day.steps))
                    }
                    .frame(height: 160)
                }
                Section {
                    Button(copied ? "Copied" : "Copy summary") {
                        probes.refreshLogs()
                        UIPasteboard.general.string = probes.summary()
                        copied = true
                    }
                    if !probes.status.isEmpty {
                        Text(probes.status).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("OL Probe")
            .onAppear { probes.refreshLogs() }
            .refreshable { probes.refreshLogs() }
        }
    }
}
