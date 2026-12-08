import Foundation
import AVFoundation
import Network
import Observation
import EstadioCore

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

    let player = AVPlayer()
    private(set) var state: PlaybackState = .idle
    var isMuted: Bool = false {
        didSet { player.isMuted = isMuted }
    }

    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var stalledObserver: NSObjectProtocol?
    private var failedToEndObserver: NSObjectProtocol?
    private var stallWatchdogTask: Task<Void, Never>?
    private var pathMonitor: NWPathMonitor?

    private var currentURL: URL?
    private var currentBufferProfile: BufferProfile = .maximumStability
    private var retryCount = 0
    private let maxRetries = 4

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func play(url: URL, bufferProfile: BufferProfile = .maximumStability) {
        currentURL = url
        currentBufferProfile = bufferProfile
        retryCount = 0
        configureAudioSession()
        startNetworkMonitor()
        startStream(url: url)
    }

    func stop() {
        cleanupObservers()
        pathMonitor?.cancel()
        pathMonitor = nil
        currentURL = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        state = .idle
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

    private func startStream(url: URL) {
        cleanupObservers()

        state = retryCount == 0 ? .connecting : .retrying(attempt: retryCount)

        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = currentBufferProfile.forwardBufferDuration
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
            retryCount = 0
            state = .playing
        case .waitingToPlayAtSpecifiedRate:
            if case .playing = state {
                state = .buffering
            }
            scheduleStallRecovery()
        case .paused:
            stallWatchdogTask?.cancel()
            stallWatchdogTask = nil
        @unknown default:
            break
        }
    }

    private func scheduleStallRecovery() {
        stallWatchdogTask?.cancel()
        stallWatchdogTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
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
        case .failed:
            triggerReconnect(reason: errorMessage ?? "No se pudo conectar con la emisión en directo.")
        case .unknown:
            break
        @unknown default:
            break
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
