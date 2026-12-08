import Foundation

public struct WidgetChannelSnapshot: Codable, Sendable, Identifiable, Hashable {
    public let streamID: Int
    public let name: String
    public let programTitle: String?
    public let programEnd: Date?

    public var id: Int { streamID }

    public init(streamID: Int, name: String, programTitle: String?, programEnd: Date?) {
        self.streamID = streamID
        self.name = name
        self.programTitle = programTitle
        self.programEnd = programEnd
    }
}

public enum WidgetSnapshotStore {
    public static let appGroupID = "group.com.estadiotv.shared"
    private static let key = "estadio.widget.favoritesSnapshot"

    public static func save(_ items: [WidgetChannelSnapshot]) {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = try? JSONEncoder().encode(items) else {
            return
        }
        defaults.set(data, forKey: key)
    }

    public static func load() -> [WidgetChannelSnapshot] {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = defaults.data(forKey: key),
              let items = try? JSONDecoder().decode([WidgetChannelSnapshot].self, from: data) else {
            return []
        }
        return items
    }
}
