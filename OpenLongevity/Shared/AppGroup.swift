import Foundation
import Sync

/// The container the app and the widget share.
enum AppGroup {
    static let id = "group.io.github.alierbsh.openlongevity"

    static var glanceURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)?.appendingPathComponent(GlanceFile.name)
    }
}
