import SwiftUI
import AVFoundation
import EstadioCore

struct PlayerSheetView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let initialChannel: LiveChannel

    @State private var primaryChannel: LiveChannel
    @State private var secondaryChannel: LiveChannel?
    @State private var primaryController = StreamPlayerController()
    @State private var secondaryController = StreamPlayerController()

    @State private var isMultiview = false
    @State private var audioFocusOnPrimary = true
    @State private var showHUD = true
    @State private var showZappingDrawer = false
    @State private var selectingForSecondary = false
    @State private var isAspectFill = false
    @State private var hudHideTask: Task<Void, Never>?

    init(channel: LiveChannel) {
        self.initialChannel = channel
        _primaryChannel = State(initialValue: channel)
    }

    private var videoGravity: AVLayerVideoGravity {
        isAspectFill ? .resizeAspectFill : .resizeAspect
    }

    private var previousChannel: LiveChannel? {
        store.previousChannel(excluding: primaryChannel.streamID)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isMultiview {
                multiviewContent
            } else {
                singleVideoLayer(
                    controller: primaryController,
                    channel: primaryChannel
                )
            }

            if showHUD {
                hudOverlay
                    .transition(.opacity)
            }

            if showZappingDrawer {
                HStack(spacing: 0) {
                    Spacer()
                    QuickZappingDrawer(
                        channels: store.visibleChannels,
                        favoriteIDs: store.favoriteStreamIDs,
                        activeChannelID: primaryChannel.streamID,
                        secondaryChannelID: secondaryChannel?.streamID,
                        currentProgramFor: { store.currentProgram(for: $0) },
                        isSelectingSecondary: selectingForSecondary,
                        onSelectChannel: { selected in
                            if selectingForSecondary {
                                switchSecondaryChannel(to: selected)
                                selectingForSecondary = false
                            } else {
                                switchPrimaryChannel(to: selected)
                            }
                            scheduleHUDHide()
                        },
                        onClose: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showZappingDrawer = false
                                selectingForSecondary = false
                            }
                        }
                    )
                }
                .transition(.move(edge: .trailing))
            }
        }
        .statusBarHidden(!showHUD)
        .task {
            startPrimaryStream(channel: primaryChannel)
            scheduleHUDHide()
        }
        .onDisappear {
            hudHideTask?.cancel()
            primaryController.stop()
            secondaryController.stop()
        }
    }

    // MARK: - Capas de Vídeo

    private func singleVideoLayer(controller: StreamPlayerController, channel: LiveChannel) -> some View {
        ZStack {
            NativeVideoPlayerView(
                player: controller.player,
                videoGravity: videoGravity,
                allowsPiP: !isMultiview
            )
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showHUD.toggle()
                }
                if showHUD { scheduleHUDHide() }
            }

            statusOverlay(for: controller.state, channelName: channel.name)
        }
    }

    private var multiviewContent: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let layout = isLandscape ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))

            layout {
                multiviewPane(
                    controller: primaryController,
                    channel: primaryChannel,
                    isAudioActive: audioFocusOnPrimary,
                    label: "PANTALLA 1"
                ) {
                    audioFocusOnPrimary = true
                    updateAudioMuteState()
                }

                if let secondaryChannel {
                    multiviewPane(
                        controller: secondaryController,
                        channel: secondaryChannel,
                        isAudioActive: !audioFocusOnPrimary,
                        label: "PANTALLA 2"
                    ) {
                        audioFocusOnPrimary = false
                        updateAudioMuteState()
                    }
                } else {
                    Button {
                        selectingForSecondary = true
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showZappingDrawer = true
                        }
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "plus.rectangle.on.rectangle")
                                .font(.largeTitle)
                            Text("Elegir segundo partido")
                                .font(.headline)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(EstadioTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
    }

    private func multiviewPane(
        controller: StreamPlayerController,
        channel: LiveChannel,
        isAudioActive: Bool,
        label: String,
        onSelectAudio: @escaping () -> Void
    ) -> some View {
        ZStack(alignment: .bottomLeading) {
            NativeVideoPlayerView(
                player: controller.player,
                videoGravity: .resizeAspect,
                allowsPiP: false
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isAudioActive ? EstadioTheme.liveRed : Color.white.opacity(0.15), lineWidth: isAudioActive ? 2.5 : 1)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                onSelectAudio()
                withAnimation(.easeInOut(duration: 0.2)) {
                    showHUD = true
                }
                scheduleHUDHide()
            }

            statusOverlay(for: controller.state, channelName: channel.name)

            HStack(spacing: 6) {
                Image(systemName: isAudioActive ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .foregroundStyle(isAudioActive ? EstadioTheme.liveRed : .white.opacity(0.75))
                Text("\(label) • \(channel.name)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.black.opacity(0.65), in: Capsule())
            .padding(10)
        }
    }

    @ViewBuilder
    private func statusOverlay(for state: StreamPlayerController.PlaybackState, channelName: String) -> some View {
        switch state {
        case .connecting:
            VStack(spacing: 10) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
                Text("Conectando con \(channelName)…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(16)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        case .buffering:
            VStack(spacing: 10) {
                ProgressView()
                    .tint(.white)
                Text("Estabilizando directo…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(14)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        case .retrying(let attempt):
            VStack(spacing: 10) {
                ProgressView()
                    .tint(EstadioTheme.liveRed)
                Text("Arrancando emisión (intento \(attempt))…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(16)
            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        case .failed(let message):
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title)
                    .foregroundStyle(EstadioTheme.liveRed)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Button("Reintentar") {
                    startPrimaryStream(channel: primaryChannel)
                }
                .buttonStyle(.borderedProminent)
                .tint(EstadioTheme.liveRed)
            }
            .padding(20)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
        case .idle, .playing:
            EmptyView()
        }
    }

    // MARK: - HUD Deportivo

    private var hudOverlay: some View {
        VStack {
            HStack(spacing: 12) {
                Button {
                    primaryController.stop()
                    secondaryController.stop()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Cerrar reproductor")

                ChannelLogoView(urlString: primaryChannel.iconURL, name: primaryChannel.name)
                    .scaleEffect(0.75)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(primaryChannel.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("EN VIVO")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(EstadioTheme.liveRed, in: Capsule())
                    }
                    if let program = store.currentProgram(for: primaryChannel.streamID) {
                        Text(program.title)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                }

                Spacer()

                if let prev = previousChannel {
                    Button {
                        switchPrimaryChannel(to: prev)
                        scheduleHUDHide()
                    } label: {
                        Label("Último", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }

                if horizontalSizeClass == .regular {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isMultiview.toggle()
                            if !isMultiview {
                                secondaryController.stop()
                                secondaryChannel = nil
                                audioFocusOnPrimary = true
                                updateAudioMuteState()
                            } else if secondaryChannel == nil {
                                selectingForSecondary = true
                                showZappingDrawer = true
                            }
                        }
                        scheduleHUDHide()
                    } label: {
                        Image(systemName: isMultiview ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(isMultiview ? EstadioTheme.liveRed : .white)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Multivista 2x")
                }

                Button {
                    isAspectFill.toggle()
                    scheduleHUDHide()
                } label: {
                    Image(systemName: isAspectFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Relación de aspecto")

                AirPlayRouteButton()
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
                    .accessibilityLabel("AirPlay")

                Button {
                    selectingForSecondary = false
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showZappingDrawer.toggle()
                    }
                    scheduleHUDHide()
                } label: {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Zapping Rápido")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 20)
            .background(
                LinearGradient(
                    colors: [.black.opacity(0.75), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Spacer()

            HStack(spacing: 16) {
                Button {
                    stepChannel(offset: -1)
                } label: {
                    Label("Anterior", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                RoundedRectangle(cornerRadius: 2)
                    .fill(EstadioTheme.liveRed)
                    .frame(height: 3)

                Button {
                    stepChannel(offset: 1)
                } label: {
                    Label("Siguiente", systemImage: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(
                LinearGradient(
                    colors: [.clear, .black.opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    // MARK: - Acciones de reproducción

    private func startPrimaryStream(channel: LiveChannel) {
        guard let server = store.activeServer,
              let password = store.password(for: server),
              let url = channel.streamURL(server: server, password: password) else {
            return
        }
        store.markAsWatched(streamID: channel.streamID)
        primaryController.play(url: url, bufferProfile: store.bufferProfile)
        updateAudioMuteState()
    }

    private func switchPrimaryChannel(to channel: LiveChannel) {
        primaryChannel = channel
        startPrimaryStream(channel: channel)
    }

    private func switchSecondaryChannel(to channel: LiveChannel) {
        guard let server = store.activeServer,
              let password = store.password(for: server),
              let url = channel.streamURL(server: server, password: password) else {
            return
        }
        secondaryChannel = channel
        secondaryController.play(url: url, bufferProfile: store.bufferProfile)
        updateAudioMuteState()
    }

    private func stepChannel(offset: Int) {
        let list = store.visibleChannels
        guard !list.isEmpty,
              let currentIndex = list.firstIndex(where: { $0.streamID == primaryChannel.streamID }) else {
            return
        }
        let nextIndex = (currentIndex + offset + list.count) % list.count
        switchPrimaryChannel(to: list[nextIndex])
        scheduleHUDHide()
    }

    private func updateAudioMuteState() {
        primaryController.isMuted = isMultiview ? !audioFocusOnPrimary : false
        secondaryController.isMuted = isMultiview ? audioFocusOnPrimary : true
    }

    private func scheduleHUDHide() {
        hudHideTask?.cancel()
        hudHideTask = Task {
            try? await Task.sleep(for: .seconds(4.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                showHUD = false
            }
        }
    }
}
