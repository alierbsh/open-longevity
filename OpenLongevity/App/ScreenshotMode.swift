import SwiftUI

/// The README's pictures, taken on a simulator (the Screenshots workflow): `-OLScreen today` opens the app on sample
/// data, without the first-run pages, on that screen: today, recovery, sleep, load, daytime, vitals, trends,
/// healthspan, calm (Today in the calm view), settings, widgets (every widget drawn on one page), or the Training
/// tab's: training, trainlog (a day being written), lift, workout; meaning is Today with the block that a night
/// outside its range brings. Only the launch argument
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
    /// `-OLNumbers 1`: the widgets with the measures' numbers on, as the switch in Settings sets them.
    static let numbers = on && UserDefaults.standard.bool(forKey: "OLNumbers")
    /// `-OLDemo 1`, for the workflow's film: a scene plays its opening again and, on Today, the lens goes back through
    /// the nights and returns as it does under a finger. A simulator draws a scene's first moments in fits and starts,
    /// so a film of the launch alone misses the opening.
    static let demo = on && UserDefaults.standard.bool(forKey: "OLDemo")
    /// The film is made in slow motion and sped up again afterwards: a build machine's simulator draws a busy scene
    /// only a few times a second, and slowed this many times those are frames enough for smooth movement.
    static let slow: Double = demo ? 5 : 1

    /// The tab the screen is on: 0 Today, 1 Training, 2 Trends, 3 Healthspan.
    static var tab: Int {
        switch screen {
        case "training", "trainlog", "lift", "workout": return 1
        case "trends": return 2
        case "healthspan": return 3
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

extension Animation {
    /// The animation as written, except in the workflow's film, where it is slowed like everything else in it.
    var filmed: Animation { ScreenshotMode.slow == 1 ? self : speed(1 / ScreenshotMode.slow) }
}
