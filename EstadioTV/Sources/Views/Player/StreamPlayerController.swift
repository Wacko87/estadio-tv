import Foundation
import AVFoundation
import MediaPlayer
import Network
import Observation
import EstadioCore
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
final class StreamPlayerController {
    enum PlaybackState: Equatable {
        case idle
        case connecting
        case playing
        case buffering
        case retrying(attempt: Int)
        case failed(String)
    }

    struct MediaTrackOption: Identifiable, Sendable, Hashable {
        let id: String
        let title: String
    }

    let player = AVPlayer()
    private let radioOverlayPlayer = AVPlayer()
    private(set) var activeRadioOverlayName: String?
    private(set) var state: PlaybackState = .idle
    var isVideoReadyForDisplay = false {
        didSet {
            if isVideoReadyForDisplay,
               let item = player.currentItem,
               item.preferredForwardBufferDuration < currentBufferProfile.forwardBufferDuration {
                item.preferredForwardBufferDuration = currentBufferProfile.forwardBufferDuration
            }
        }
    }
    private(set) var audioTracks: [MediaTrackOption] = []
    private(set) var selectedAudioTrackID: String?
    private(set) var subtitleTracks: [MediaTrackOption] = []
    private(set) var selectedSubtitleTrackID: String?
    private(set) var sleepTimerTargetDate: Date?
    private(set) var liveDelaySeconds: TimeInterval = 0
    var isMuted: Bool = false {
        didSet { player.isMuted = isMuted }
    }
    var isRadioMode: Bool = false {
        didSet { applyRadioMode() }
    }

    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var stalledObserver: NSObjectProtocol?
    private var failedToEndObserver: NSObjectProtocol?
    private var stallWatchdogTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var delayTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var pathMonitor: NWPathMonitor?

    private var currentURL: URL?
    private var currentBufferProfile: BufferProfile = .maximumStability
    private var hasStartedPlaying = false
    private var retryCount = 0
    private let maxRetries = 4
    private var remoteCommandsConfigured = false
    private var nowPlayingChannelName: String?
    private var nowPlayingProgramTitle: String?
    private var nowPlayingArtworkURL: URL?
    private var nowPlayingArtwork: MPMediaItemArtwork?

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func play(
        url: URL,
        bufferProfile: BufferProfile = .maximumStability,
        channelName: String? = nil,
        programTitle: String? = nil,
        artworkURL: URL? = nil
    ) {
        currentURL = url
        currentBufferProfile = bufferProfile
        hasStartedPlaying = false
        isVideoReadyForDisplay = false
        liveDelaySeconds = 0
        delayTask?.cancel()
        delayTask = nil
        retryCount = 0
        configureAudioSession()
        configureRemoteCommands()
        if let channelName {
            updateNowPlaying(channelName: channelName, programTitle: programTitle, artworkURL: artworkURL)
        }
        startNetworkMonitor()
        startStream(url: url)
    }

    func updateNowPlaying(channelName: String, programTitle: String?, artworkURL: URL? = nil) {
        nowPlayingChannelName = channelName
        let cleanTitle = programTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        nowPlayingProgramTitle = (cleanTitle?.isEmpty == false) ? cleanTitle : nil

        if artworkURL != nowPlayingArtworkURL {
            nowPlayingArtworkURL = artworkURL
            nowPlayingArtwork = nil
            artworkTask?.cancel()
            artworkTask = nil

            if let artworkURL {
                artworkTask = Task.detached(priority: .utility) { [weak self] in
                    guard let (data, response) = try? await URLSession.shared.data(from: artworkURL),
                          let http = response as? HTTPURLResponse,
                          (200..<300).contains(http.statusCode),
                          !Task.isCancelled,
                          let artwork = Self.makeArtwork(from: data) else {
                        return
                    }
                    await MainActor.run {
                        guard let self, self.nowPlayingArtworkURL == artworkURL else { return }
                        self.nowPlayingArtwork = artwork
                        self.refreshNowPlayingInfo()
                    }
                }
            }
        }

        refreshNowPlayingInfo()
    }

    private nonisolated static func makeArtwork(from data: Data) -> MPMediaItemArtwork? {
        #if canImport(UIKit)
        guard let image = UIImage(data: data),
              image.size.width > 0,
              image.size.height > 0 else {
            return nil
        }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        #else
        return nil
        #endif
    }

    private func refreshNowPlayingInfo() {
        #if os(iOS) || os(tvOS)
        guard let channelName = nowPlayingChannelName else { return }
        let title = nowPlayingProgramTitle ?? channelName
        let artist = nowPlayingProgramTitle != nil ? channelName : "Estadio TV"
        let isPlaying = player.timeControlStatus == .playing

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPMediaItemPropertyAlbumTitle: isRadioMode ? "Estadio TV • Radio" : "Estadio TV • En Directo",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: NSNumber(value: isRadioMode ? MPNowPlayingInfoMediaType.audio.rawValue : MPNowPlayingInfoMediaType.video.rawValue)
        ]
        if let artwork = nowPlayingArtwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #endif
    }

    func stop() {
        cleanupObservers()
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerTargetDate = nil
        delayTask?.cancel()
        delayTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        nowPlayingChannelName = nil
        nowPlayingProgramTitle = nil
        nowPlayingArtworkURL = nil
        nowPlayingArtwork = nil
        liveDelaySeconds = 0
        pathMonitor?.cancel()
        pathMonitor = nil
        currentURL = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        radioOverlayPlayer.pause()
        radioOverlayPlayer.replaceCurrentItem(with: nil)
        activeRadioOverlayName = nil
        isVideoReadyForDisplay = false
        isRadioMode = false
        state = .idle
        #if os(iOS) || os(tvOS)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }

    private func applyRadioMode() {
        guard let item = player.currentItem else { return }
        for track in item.tracks {
            if track.assetTrack?.mediaType == .video {
                track.isEnabled = !isRadioMode
            }
        }
    }

    private func configureRemoteCommands() {
        #if os(iOS) || os(tvOS)
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true
        #if os(iOS)
        UIApplication.shared.beginReceivingRemoteControlEvents()
        #endif
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = false
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.player.play()
                self?.refreshNowPlayingInfo()
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.player.pause()
                self?.refreshNowPlayingInfo()
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.player.timeControlStatus == .playing {
                    self.player.pause()
                } else {
                    self.player.play()
                }
                self.refreshNowPlayingInfo()
            }
            return .success
        }
        #endif
    }

    private func configureAudioSession() {
        #if os(iOS) || os(tvOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? session.setActive(true)
        #endif
    }

    private func startNetworkMonitor() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor [weak self] in
                guard let self, let url = self.currentURL else { return }
                if case .failed = self.state {
                    self.retryCount = 0
                    self.startStream(url: url)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.estadiotv.network-monitor"))
        pathMonitor = monitor
    }

    private func cleanupObservers() {
        statusObservation?.invalidate()
        timeControlObservation?.invalidate()
        statusObservation = nil
        timeControlObservation = nil
        if let stalledObserver {
            NotificationCenter.default.removeObserver(stalledObserver)
            self.stalledObserver = nil
        }
        if let failedToEndObserver {
            NotificationCenter.default.removeObserver(failedToEndObserver)
            self.failedToEndObserver = nil
        }
        stallWatchdogTask?.cancel()
        stallWatchdogTask = nil
    }

    func setRadioOverlay(name: String?, url: URL?) {
        guard let url, let name else {
            radioOverlayPlayer.pause()
            radioOverlayPlayer.replaceCurrentItem(with: nil)
            activeRadioOverlayName = nil
            player.isMuted = isMuted
            return
        }
        configureAudioSession()
        player.isMuted = true
        radioOverlayPlayer.replaceCurrentItem(with: AVPlayerItem(url: url))
        radioOverlayPlayer.play()
        activeRadioOverlayName = name
    }

    func setSleepTimer(until targetDate: Date?, onExpired: @escaping @MainActor () -> Void) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerTargetDate = targetDate
        guard let targetDate else { return }

        let interval = max(targetDate.timeIntervalSinceNow, 1)
        sleepTimerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(interval))
            guard !Task.isCancelled, let self else { return }
            self.sleepTimerTargetDate = nil
            onExpired()
        }
    }

    func applyLiveDelay(seconds: TimeInterval) {
        delayTask?.cancel()
        delayTask = nil

        let delta = seconds - liveDelaySeconds
        liveDelaySeconds = seconds

        if seconds == 0 {
            if let item = player.currentItem,
               let range = item.seekableTimeRanges.last?.timeRangeValue {
                let liveEdge = CMTimeAdd(range.start, range.duration)
                player.seek(to: liveEdge)
            }
            player.play()
            return
        }

        if delta > 0 {
            player.pause()
            delayTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delta))
                guard !Task.isCancelled, let self else { return }
                self.player.play()
            }
        }
    }

    private func startStream(url: URL) {
        cleanupObservers()

        state = retryCount == 0 ? .connecting : .retrying(attempt: retryCount)

        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        // Arranca con buffer corto (2 s) para mostrar vídeo rápido y sube al perfil elegido al pintar el primer frame.
        item.preferredForwardBufferDuration = min(2.0, currentBufferProfile.forwardBufferDuration)
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            let itemStatus = observedItem.status
            let errorMessage = observedItem.error?.localizedDescription
            Task { @MainActor [weak self] in
                self?.handleItemStatus(itemStatus, errorMessage: errorMessage)
            }
        }

        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observedPlayer, _ in
            let controlStatus = observedPlayer.timeControlStatus
            Task { @MainActor [weak self] in
                self?.handleTimeControlStatus(controlStatus)
            }
        }

        stalledObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemPlaybackStalled,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleStallRecovery()
            }
        }

        failedToEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.triggerReconnect(reason: "Se interrumpió la recepción del directo.")
            }
        }

        player.replaceCurrentItem(with: item)
        player.isMuted = isMuted
        player.play()
    }

    private func handleTimeControlStatus(_ controlStatus: AVPlayer.TimeControlStatus) {
        switch controlStatus {
        case .playing:
            stallWatchdogTask?.cancel()
            stallWatchdogTask = nil
            hasStartedPlaying = true
            retryCount = 0
            state = .playing
            refreshNowPlayingInfo()
        case .waitingToPlayAtSpecifiedRate:
            if case .playing = state {
                state = .buffering
            }
            scheduleStallRecovery()
        case .paused:
            stallWatchdogTask?.cancel()
            stallWatchdogTask = nil
            refreshNowPlayingInfo()
        @unknown default:
            break
        }
    }

    private func scheduleStallRecovery() {
        stallWatchdogTask?.cancel()
        let timeoutSeconds: Int = hasStartedPlaying ? 8 : 25
        stallWatchdogTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            guard !Task.isCancelled, let self else { return }
            if self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                self.triggerReconnect(reason: "Tiempo de espera agotado al recuperar el directo.")
            }
        }
    }

    private func handleItemStatus(_ status: AVPlayerItem.Status, errorMessage: String?) {
        switch status {
        case .readyToPlay:
            state = .playing
            applyRadioMode()
            refreshNowPlayingInfo()
            Task { await refreshMediaTracks() }
        case .failed:
            triggerReconnect(reason: errorMessage ?? "No se pudo conectar con la emisión en directo.")
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    func selectAudioTrack(id: String) {
        guard let item = player.currentItem,
              let index = Int(id) else { return }
        Task {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .audible),
                  index >= 0, index < group.options.count else { return }
            item.select(group.options[index], in: group)
            selectedAudioTrackID = id
        }
    }

    func selectSubtitleTrack(id: String?) {
        guard let item = player.currentItem else { return }
        Task {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) else { return }
            if let id, let index = Int(id), index >= 0, index < group.options.count {
                item.select(group.options[index], in: group)
                selectedSubtitleTrackID = id
            } else {
                item.select(nil, in: group)
                selectedSubtitleTrackID = nil
            }
        }
    }

    private func refreshMediaTracks() async {
        guard let item = player.currentItem else { return }
        let asset = item.asset
        if let audioGroup = try? await asset.loadMediaSelectionGroup(for: .audible) {
            audioTracks = audioGroup.options.enumerated().map { idx, opt in
                MediaTrackOption(id: String(idx), title: opt.displayName)
            }
            let current = item.currentMediaSelection.selectedMediaOption(in: audioGroup)
            if let current, let idx = audioGroup.options.firstIndex(of: current) {
                selectedAudioTrackID = String(idx)
            }
        } else {
            audioTracks = []
            selectedAudioTrackID = nil
        }

        if let subGroup = try? await asset.loadMediaSelectionGroup(for: .legible) {
            subtitleTracks = subGroup.options.enumerated().map { idx, opt in
                MediaTrackOption(id: String(idx), title: opt.displayName)
            }
            let current = item.currentMediaSelection.selectedMediaOption(in: subGroup)
            if let current, let idx = subGroup.options.firstIndex(of: current) {
                selectedSubtitleTrackID = String(idx)
            } else {
                selectedSubtitleTrackID = nil
            }
        } else {
            subtitleTracks = []
            selectedSubtitleTrackID = nil
        }
    }

    private func triggerReconnect(reason: String) {
        guard let url = currentURL else { return }
        if retryCount < maxRetries {
            retryCount += 1
            state = .retrying(attempt: retryCount)
            let delay = Double(retryCount) * 1.2
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard let self, self.currentURL == url else { return }
                self.startStream(url: url)
            }
        } else {
            state = .failed(reason)
        }
    }
}
