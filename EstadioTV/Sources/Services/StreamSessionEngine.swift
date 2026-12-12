import Foundation
import Observation
import EstadioCore

@MainActor
@Observable
final class StreamSessionEngine {
    let primaryController: StreamPlayerController
    let secondaryController = StreamPlayerController()

    private(set) var currentSource: PlaybackSource
    private(set) var secondaryChannel: LiveChannel?
    private(set) var isMultiview = false
    private(set) var audioFocusOnPrimary = true
    private(set) var bannerText: String?

    private var triedBackupIDs: Set<Int> = []
    private var tdtOptionIndex = 0
    private var bannerDismissTask: Task<Void, Never>?

    init(initialSource: PlaybackSource, primaryController: StreamPlayerController) {
        self.currentSource = initialSource
        self.primaryController = primaryController
    }

    func load(source: PlaybackSource, store: LibraryStore, tdtStore: TDTStore) {
        currentSource = source
        triedBackupIDs = []
        tdtOptionIndex = 0
        startPrimaryStream(store: store, tdtStore: tdtStore)
    }

    func startPrimaryStream(store: LibraryStore, tdtStore: TDTStore) {
        switch currentSource {
        case .xtream(let channel, let catchup):
            guard let server = store.activeServer,
                  let password = store.password(for: server) else {
                return
            }

            let targetURL: URL?
            if let catchup {
                let minutes = max(Int(catchup.end.timeIntervalSince(catchup.start) / 60), 30)
                targetURL = channel.timeshiftURL(server: server, password: password, start: catchup.start, durationMinutes: minutes)
                    ?? channel.streamURL(server: server, password: password)
            } else {
                targetURL = channel.streamURL(server: server, password: password)
            }

            guard let url = targetURL else { return }
            store.markAsWatched(streamID: channel.streamID)
            let title = catchup?.title ?? store.currentProgram(for: channel.streamID)?.title
            primaryController.play(
                url: url,
                bufferProfile: store.bufferProfile,
                channelName: channel.name,
                programTitle: title,
                artworkURL: channel.safeIconURL
            )
            updateAudioMuteState()

        case .tdt(let channel):
            guard tdtOptionIndex < channel.streamURLs.count else { return }
            let url = channel.streamURLs[tdtOptionIndex]
            let title = tdtStore.currentProgram(for: channel)?.title
            primaryController.isRadioMode = channel.isRadio
            primaryController.play(
                url: url,
                bufferProfile: store.bufferProfile,
                channelName: channel.name,
                programTitle: title,
                artworkURL: channel.logoURL
            )
            updateAudioMuteState()
        }
    }

    func attemptFailover(store: LibraryStore, tdtStore: TDTStore) {
        switch currentSource {
        case .xtream(let channel, _):
            triedBackupIDs.insert(channel.streamID)
            let backups = store.backupChannels(for: channel)
            guard let nextBackup = backups.first(where: { !triedBackupIDs.contains($0.streamID) }) else {
                return
            }
            triedBackupIDs.insert(nextBackup.streamID)
            showBanner("Canal sin señal • Saltando a espejo: \(nextBackup.name)", duration: .seconds(4))
            switchPrimaryChannel(to: nextBackup, store: store, tdtStore: tdtStore)

        case .tdt(let channel):
            let nextIndex = tdtOptionIndex + 1
            guard nextIndex < channel.streamURLs.count else { return }
            tdtOptionIndex = nextIndex
            showBanner("Probando fuente alternativa \(nextIndex + 1)…", duration: .seconds(3))
            startPrimaryStream(store: store, tdtStore: tdtStore)
        }
    }

    func switchPrimaryChannel(to channel: LiveChannel, store: LibraryStore, tdtStore: TDTStore) {
        currentSource = .xtream(channel, catchup: nil)
        startPrimaryStream(store: store, tdtStore: tdtStore)
    }

    func switchSecondaryChannel(to channel: LiveChannel, store: LibraryStore) {
        guard let server = store.activeServer,
              let password = store.password(for: server),
              let url = channel.streamURL(server: server, password: password) else {
            return
        }
        secondaryChannel = channel
        secondaryController.play(url: url, bufferProfile: store.bufferProfile)
        updateAudioMuteState()
    }

    func stepChannel(
        offset: Int,
        xtreamList: [LiveChannel],
        store: LibraryStore,
        tdtStore: TDTStore
    ) -> Bool {
        switch currentSource {
        case .xtream(let ch, _):
            guard !xtreamList.isEmpty,
                  let currentIndex = xtreamList.firstIndex(where: { $0.streamID == ch.streamID }) else {
                return false
            }
            let nextIndex = (currentIndex + offset + xtreamList.count) % xtreamList.count
            switchPrimaryChannel(to: xtreamList[nextIndex], store: store, tdtStore: tdtStore)
            return true

        case .tdt(let ch):
            let list = (ch.isRadio ? tdtStore.radioChannels : tdtStore.tvChannels).filter { !$0.isWebOnly }
            guard !list.isEmpty,
                  let currentIndex = list.firstIndex(where: { $0.id == ch.id }) else {
                return false
            }
            let nextIndex = (currentIndex + offset + list.count) % list.count
            tdtOptionIndex = 0
            currentSource = .tdt(list[nextIndex])
            startPrimaryStream(store: store, tdtStore: tdtStore)
            return true
        }
    }

    func toggleMultiview() -> Bool {
        isMultiview.toggle()
        if !isMultiview {
            secondaryController.stop()
            secondaryChannel = nil
            audioFocusOnPrimary = true
            updateAudioMuteState()
        }
        return isMultiview && secondaryChannel == nil
    }

    func setAudioFocus(onPrimary: Bool) {
        audioFocusOnPrimary = onPrimary
        updateAudioMuteState()
    }

    func updateAudioMuteState() {
        primaryController.isMuted = isMultiview ? !audioFocusOnPrimary : false
        secondaryController.isMuted = isMultiview ? audioFocusOnPrimary : true
    }

    func showBanner(_ text: String, duration: Duration) {
        bannerDismissTask?.cancel()
        bannerText = text
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.bannerText = nil
        }
    }

    func stopSecondary() {
        bannerDismissTask?.cancel()
        secondaryController.stop()
    }
}
