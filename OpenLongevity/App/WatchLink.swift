import Foundation
import Sync
import WatchConnectivity

/// Hands the glance to the watch app, which only shows it (decision 4: the phone is the brain). The latest
/// glance goes as the application context; while a complication is on the face, also as complication info,
/// which wakes the watch app to refresh it (a daily budget the system sets).
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Sends the glance the widgets read, if a watch with the app is paired.
    func sendLatest() {
        guard let url = AppGroup.glanceURL, let data = try? Data(contentsOf: url) else { return }
        send(data)
    }

    private func send(_ data: Data) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        if session.applicationContext["glance"] as? Data == data { return }
        try? session.updateApplicationContext(["glance": data])
        if session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0 {
            session.transferCurrentComplicationUserInfo(["glance": data])
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated { sendLatest() }
    }

    /// The watch app was installed, or another watch was paired.
    func sessionWatchStateDidChange(_ session: WCSession) {
        sendLatest()
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
