import Foundation
import Presentation
import Sync
import WidgetKit

/// The timeline both widget sets share, on the phone and on the watch: the glance the app wrote last.

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance?
}

struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: Date(), glance: nil) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        // The app reloads the timelines after each update; this keeps the "this morning / yesterday" words true.
        completion(Timeline(entries: [current()], policy: .after(Date().addingTimeInterval(60 * 60))))
    }

    func current() -> GlanceEntry {
        GlanceEntry(date: Date(), glance: AppGroup.glanceURL.flatMap { GlanceFile.read(from: $0) })
    }
}

/// The language the app wrote the glance in; before the first update, the phone's.
func widgetLanguage(_ glance: Glance?) -> Language {
    if let lang = glance?.lang { return lang }
    return Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true ? .tr : .en
}

