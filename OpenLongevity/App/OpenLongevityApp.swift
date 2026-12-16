import SwiftUI
import WidgetKit

@main
struct OpenLongevityApp: App {
    @ObservedObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    init() {
        WatchLink.shared.start()
        BackgroundUpdates.shared.start {
            await AppModel.shared.backgroundSync()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .fullScreenCover(isPresented: Binding(get: { !model.onboarded }, set: { if !$0 { model.finishOnboarding() } })) {
                    OnboardingView().environmentObject(model)
                }
                .task { await model.load() }
                .onChange(of: phase) { _, now in
                    guard now == .active else { return }
                    // The lifting log is unreadable while the phone is locked: read now if it was not yet.
                    LiftStore.shared.load()
                    // The Steps widget reads Health itself; the app being open is a good moment for it.
                    WidgetCenter.shared.reloadTimelines(ofKind: "OpenLongevity.steps")
                    WidgetCenter.shared.reloadTimelines(ofKind: "OpenLongevity.stepsSleep")
                    Task { await model.refresh() }
                }
        }
    }
}
