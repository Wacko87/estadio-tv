import Foundation
import Observation
import EstadioCore

struct WebChannelTarget: Identifiable, Hashable {
    var id: String { channel.id }
    let channel: TDTChannel
    let url: URL
}

@MainActor
@Observable
final class PlaybackSession {
    enum Presentation: Equatable {
        case hidden
        case full
        case minimized
    }

    enum ActiveTarget: Identifiable, Equatable {
        case native(PlaybackRequest)
        case web(WebChannelTarget)

        var id: String {
            switch self {
            case .native(let request): "native-\(request.id)"
            case .web(let target): "web-\(target.id)"
            }
        }
    }

    private(set) var activeTarget: ActiveTarget?
    private(set) var presentation: Presentation = .hidden
    let playerController: StreamPlayerController

    init(playerController: StreamPlayerController = StreamPlayerController()) {
        self.playerController = playerController
    }

    var isMinimized: Bool {
        presentation == .minimized
    }

    var nativeRequest: PlaybackRequest? {
        if case .native(let request) = activeTarget { return request }
        return nil
    }

    var webTarget: WebChannelTarget? {
        if case .web(let target) = activeTarget { return target }
        return nil
    }

    func play(channel: LiveChannel, catchup: EPGProgram? = nil, currentProgram: EPGProgram? = nil) {
        let newRequest = PlaybackRequest(channel: channel, catchupProgram: catchup)
        if nativeRequest?.id != newRequest.id {
            playerController.stop()
        }
        activeTarget = .native(newRequest)
        presentation = .full
        LiveActivityManager.startOrUpdate(channel: channel, program: catchup ?? currentProgram)
    }

    func play(tdtChannel: TDTChannel) {
        if tdtChannel.isWebOnly, let webURL = tdtChannel.webURL {
            playerController.stop()
            LiveActivityManager.endCurrent()
            activeTarget = .web(WebChannelTarget(channel: tdtChannel, url: webURL))
            presentation = .full
            return
        }
        let newRequest = PlaybackRequest(tdtChannel: tdtChannel)
        if nativeRequest?.id != newRequest.id {
            playerController.stop()
        }
        activeTarget = .native(newRequest)
        presentation = .full
    }

    func minimize() {
        guard activeTarget != nil else { return }
        presentation = .minimized
    }

    func expand() {
        guard activeTarget != nil else { return }
        presentation = .full
    }

    func setWebMinimized(_ minimized: Bool) {
        guard webTarget != nil else { return }
        presentation = minimized ? .minimized : .full
    }

    func close() {
        playerController.stop()
        LiveActivityManager.endCurrent()
        activeTarget = nil
        presentation = .hidden
    }
}
