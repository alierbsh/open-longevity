import Foundation
import Presentation

/// The widget's state: the glance the app wrote last, in the App Group container. On the phone it can be
/// read after the first unlock since boot, so the lock screen shows it while Health itself is closed
/// (the probe of 10 December 2026: widget reads of Health fail with error 6 while locked).
public enum GlanceFile {
    public static let name = "glance.json"

    public static func write(_ g: Glance, to url: URL) throws {
        let data = try JSONEncoder().encode(g)
        #if os(iOS) || os(watchOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // Out of backups: the phone writes it again at its next update, and the watch gets it again from the phone.
        var file = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    public static func read(from url: URL) -> Glance? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Glance.self, from: data)
    }
}
