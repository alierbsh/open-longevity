import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab = ScreenshotMode.tab

    var body: some View {
        #if DEBUG
        // The Screenshots workflow's own pages: every widget drawn on one, and Settings without its sheet.
        if ScreenshotMode.screen == "widgets" {
            WidgetGallery()
        } else if ScreenshotMode.screen == "settings" {
            SettingsView().preferredColorScheme(.dark)
        } else {
            tabs
        }
        #else
        tabs
        #endif
    }

    var tabs: some View {
        TabView(selection: $tab) {
            Tab(model.tr ? "Bugün" : "Today", systemImage: "sun.max", value: 0) { TodayView() }
            Tab(model.tr ? "Eğilimler" : "Trends", systemImage: "chart.line.uptrend.xyaxis", value: 1) { TrendsView() }
            Tab(model.tr ? "Uzun vade" : "Healthspan", systemImage: "hourglass", value: 2) { HealthspanView() }
        }
        .tint(Theme.accentLight)
        .preferredColorScheme(.dark)
        // Text grows with the phone's setting up to the third accessibility size; the cards reflow there.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}
