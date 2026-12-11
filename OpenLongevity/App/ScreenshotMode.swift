import Foundation

/// The README's pictures, taken on a simulator (the Screenshots workflow): `-OLScreen today` opens the app on sample
/// data, without the first-run pages, on that screen: today, recovery, sleep, load, daytime, vitals, trends,
/// healthspan, calm (Today in the calm view), or widgets (every widget drawn on one page). Only the launch argument
/// turns it on; nothing is saved. Debug builds only: the workflow builds one, and a release build (the phone's, the
/// App Store's) has no way into it.
enum ScreenshotMode {
    #if DEBUG
    static let screen: String? = UserDefaults.standard.string(forKey: "OLScreen")
    #else
    static let screen: String? = nil
    #endif
    static var on: Bool { screen != nil }
    /// `-OLScroll 700`: how far down the page to start, in points.
    static let scroll: Double? = on ? UserDefaults.standard.object(forKey: "OLScroll").flatMap { Double("\($0)") } : nil

    /// The tab the screen is on: 0 Today, 1 Trends, 2 Healthspan.
    static var tab: Int {
        switch screen {
        case "trends": return 1
        case "healthspan": return 2
        default: return 0
        }
    }

    /// The page to open over Today.
    static var detail: DetailKind? {
        switch screen {
        case "recovery": return .recovery
        case "sleep": return .sleep
        case "load": return .load
        case "daytime": return .daytime
        case "vitals": return .vitals
        default: return nil
        }
    }
}
