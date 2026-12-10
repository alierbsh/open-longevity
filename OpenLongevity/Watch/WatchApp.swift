import Presentation
import SwiftUI
import Sync
import WatchConnectivity
import WatchKit
import WidgetKit

/// The watch only shows (decision 4: the phone is the brain). The phone sends the glance it wrote for its
/// widgets; the watch keeps it in its own App Group container for the complications.
@main
struct OpenLongevityWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @ObservedObject private var store = WatchStore.shared

    var body: some Scene {
        WindowGroup {
            WatchRootView().environmentObject(store)
        }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchStore.shared.activate()
    }

    /// The phone's transfers can wake the app in the background; each task ends once nothing is pending.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let link = task as? WKWatchConnectivityRefreshBackgroundTask {
                WatchStore.shared.hold(link)
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}

final class WatchStore: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchStore()

    @Published private(set) var glance: Glance?
    private var tasks: [WKWatchConnectivityRefreshBackgroundTask] = []

    override private init() {
        super.init()
        glance = AppGroup.glanceURL.flatMap { GlanceFile.read(from: $0) }
        activate()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.delegate == nil { session.delegate = self }
        if session.activationState != .activated { session.activate() }
    }

    func hold(_ task: WKWatchConnectivityRefreshBackgroundTask) {
        activate()
        DispatchQueue.main.async {
            self.tasks.append(task)
            self.finishIfIdle()
        }
    }

    private func finishIfIdle() {
        let session = WCSession.default
        guard session.activationState == .activated, !session.hasContentPending else { return }
        tasks.forEach { $0.setTaskCompletedWithSnapshot(false) }
        tasks.removeAll()
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let data = session.receivedApplicationContext["glance"] as? Data { receive(data) }
        DispatchQueue.main.async { self.finishIfIdle() }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let data = applicationContext["glance"] as? Data { receive(data) }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = userInfo["glance"] as? Data { receive(data) }
    }

    private func receive(_ data: Data) {
        guard let g = try? JSONDecoder().decode(Glance.self, from: data) else { return }
        if let url = AppGroup.glanceURL { try? GlanceFile.write(g, to: url) }
        WidgetCenter.shared.reloadAllTimelines()
        DispatchQueue.main.async {
            self.glance = g
            self.finishIfIdle()
        }
    }
}
