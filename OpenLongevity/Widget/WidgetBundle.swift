import SwiftUI
import WidgetKit

/// The phone's widgets. On its own in this file: the app draws the same views for its pictures of them and takes every
/// other file of this folder, but an app cannot hold a second entry point.
@main
struct OpenLongevityWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StepsWidget()
        StepsSleepWidget()
        SleepWidget()
        LoadWidget()
        HealthspanWidget()
        RangeWidgets().body
    }
}
