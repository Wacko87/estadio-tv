import Foundation
import ActivityKit
import EstadioCore

@MainActor
enum LiveActivityManager {
    static func startOrUpdate(channel: LiveChannel, program: EPGProgram?) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let title = program?.title ?? "Emisión en directo"
        let endDate = program?.end
        let channelName = channel.name
        let streamID = channel.streamID

        Task {
            let state = EstadioActivityAttributes.ContentState(
                programTitle: title,
                endDate: endDate,
                isLive: true
            )
            let content = ActivityContent(state: state, staleDate: endDate)

            var updated = false
            for activity in Activity<EstadioActivityAttributes>.activities {
                if activity.attributes.streamID == streamID {
                    await activity.update(content)
                    updated = true
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            if !updated {
                let attributes = EstadioActivityAttributes(channelName: channelName, streamID: streamID)
                _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }

    static func endCurrent() {
        Task {
            for activity in Activity<EstadioActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
