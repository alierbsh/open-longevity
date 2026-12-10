import SwiftUI

@main
struct OpenLongevityApp: App {
    @ObservedObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    init() {
        BackgroundUpdates.shared.start {
            await AppModel.shared.backgroundSync()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .task { await model.load() }
                .onChange(of: phase) { _, now in
                    if now == .active { Task { await model.refresh() } }
                }
        }
    }
}
