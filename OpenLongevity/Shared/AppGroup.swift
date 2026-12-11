import Foundation
import Sync

/// The container the app and the widget share.
enum AppGroup {
    static let id = "group.io.github.alierbsh.openlongevity"

    static var glanceURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)?.appendingPathComponent(GlanceFile.name)
    }
}

extension URL {
    /// Kept out of iCloud and computer backups (an unencrypted computer backup would hold it in the clear): all of it
    /// is worked out again from Health, which keeps its own copy end-to-end encrypted. Set after every write, since
    /// an atomic write puts a new file in place.
    func excludeFromBackup() {
        var url = self
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
