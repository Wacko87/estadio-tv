#if canImport(ActivityKit) && (os(iOS) || os(tvOS))
import ActivityKit
import Foundation

public struct EstadioActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var programTitle: String
        public var endDate: Date?
        public var isLive: Bool

        public init(programTitle: String, endDate: Date?, isLive: Bool) {
            self.programTitle = programTitle
            self.endDate = endDate
            self.isLive = isLive
        }
    }

    public var channelName: String
    public var streamID: Int

    public init(channelName: String, streamID: Int) {
        self.channelName = channelName
        self.streamID = streamID
    }
}
#endif
