import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            Tab(model.tr ? "Bugün" : "Today", systemImage: "sun.max") { TodayView() }
            Tab(model.tr ? "Eğilimler" : "Trends", systemImage: "chart.line.uptrend.xyaxis") { TrendsView() }
            Tab(model.tr ? "Uzun vade" : "Healthspan", systemImage: "hourglass") { HealthspanView() }
        }
        .tint(Theme.purpleLight)
        .preferredColorScheme(.dark)
        // Text grows with the phone's setting up to the third accessibility size; the cards reflow there.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}
