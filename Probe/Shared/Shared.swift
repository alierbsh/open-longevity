import Foundation

enum ProbeShared {
    static let appGroup = "group.io.github.alierbsh.olprobe"
    static let widgetLogKey = "widgetReads"

    struct WidgetRead: Codable, Identifiable {
        var id: Date { time }
        let time: Date
        let ok: Bool
        let errorCode: Int?
        let newestSampleAgeMinutes: Int?
    }

    static func loadWidgetReads() -> [WidgetRead] {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: widgetLogKey),
              let list = try? JSONDecoder().decode([WidgetRead].self, from: data) else { return [] }
        return list
    }

    static func appendWidgetRead(_ read: WidgetRead) {
        var list = loadWidgetReads()
        list.append(read)
        if list.count > 300 { list.removeFirst(list.count - 300) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults(suiteName: appGroup)?.set(data, forKey: widgetLogKey)
        }
    }
}
