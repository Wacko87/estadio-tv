import Foundation

public struct MomentBookmark: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public let streamID: Int
    public let channelName: String
    public let programTitle: String?
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        streamID: Int,
        channelName: String,
        programTitle: String?,
        timestamp: Date = .now
    ) {
        self.id = id
        self.streamID = streamID
        self.channelName = channelName
        self.programTitle = programTitle
        self.timestamp = timestamp
    }
}
