import SwiftUI
import AVFoundation
import EstadioCore

enum PlaybackSource: Hashable {
    case xtream(LiveChannel, catchup: EPGProgram?)
    case tdt(TDTChannel)
}

struct PlaybackRequest: Identifiable, Hashable {
    let source: PlaybackSource

    var id: String {
        switch source {
        case .xtream(let channel, let catchup):
            if let catchup {
                return "xtream-\(channel.streamID)-catchup-\(catchup.id)"
            }
            return "xtream-\(channel.streamID)-live"
        case .tdt(let channel):
            return "tdt-\(channel.id)"
        }
    }

    var displayName: String {
        switch source {
        case .xtream(let ch, _): ch.name
        case .tdt(let ch): ch.name
        }
    }

    var iconURL: URL? {
        switch source {
        case .xtream(let ch, _): ch.safeIconURL
        case .tdt(let ch): ch.logoURL
        }
    }

    var xtreamChannel: LiveChannel? {
        if case .xtream(let ch, _) = source { return ch }
        return nil
    }

    init(channel: LiveChannel, catchupProgram: EPGProgram? = nil) {
        self.source = .xtream(channel, catchup: catchupProgram)
    }

    init(tdtChannel: TDTChannel) {
        self.source = .tdt(tdtChannel)
    }
}

struct PlayerSheetView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(TDTStore.self) private var tdtStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let request: PlaybackRequest
    let primaryController: StreamPlayerController
    let onMinimize: () -> Void
    let onClose: () -> Void

    @State private var currentSource: PlaybackSource
    @State private var secondaryChannel: LiveChannel?
    @State private var secondaryController = StreamPlayerController()

    @State private var isMultiview = false
    @State private var audioFocusOnPrimary = true
    @State private var showHUD = true
    @State private var showZappingDrawer = false
    @State private var selectingForSecondary = false
    @State private var isAspectFill = false
    @State private var hudHideTask: Task<Void, Never>?

    @State private var gestureIndicator: (icon: String, value: Double)?
    @State private var dragStartValue: Double?
    @State private var triedBackupIDs: Set<Int> = []
    @State private var tdtOptionIndex = 0
    @State private var failoverBannerText: String?

    init(
        request: PlaybackRequest,
        primaryController: StreamPlayerController,
        onMinimize: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.request = request
        self.primaryController = primaryController
        self.onMinimize = onMinimize
        self.onClose = onClose
        _currentSource = State(initialValue: request.source)
    }

    private var videoGravity: AVLayerVideoGravity {
        isAspectFill ? .resizeAspectFill : .resizeAspect
    }

    private var currentDisplayName: String {
        switch currentSource {
        case .xtream(let ch, _): ch.name
        case .tdt(let ch): ch.name
        }
    }

    private var currentLogoURL: URL? {
        switch currentSource {
        case .xtream(let ch, _): ch.safeIconURL
        case .tdt(let ch): ch.logoURL
        }
    }

    private var currentProgramTitle: String? {
        if store.isAntiSpoilerEnabled { return "Modo Anti-Spoiler activo" }
        switch currentSource {
        case .xtream(let ch, let catchup):
            return catchup?.title ?? store.currentProgram(for: ch.streamID)?.title
        case .tdt(let ch):
            return tdtStore.currentProgram(for: ch)?.title
        }
    }

    private var isCatchupActive: Bool {
        if case .xtream(_, let catchup) = currentSource { return catchup != nil }
        return false
    }

    private var isTDTRadio: Bool {
        if case .tdt(let ch) = currentSource { return ch.isRadio }
        return false
    }

    private var previousChannel: LiveChannel? {
        guard case .xtream(let ch, _) = currentSource else { return nil }
        return store.previousChannel(excluding: ch.streamID)
    }

    private var zappingList: [LiveChannel] {
        guard case .xtream(let ch, _) = currentSource else { return store.visibleChannels }
        let favs = store.favoriteChannels
        if favs.contains(where: { $0.streamID == ch.streamID }) && favs.count > 1 {
            return favs
        }
        return store.visibleChannels
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isMultiview {
                multiviewContent
            } else {
                singleVideoLayer(
                    controller: primaryController,
                    channelName: currentDisplayName
                )
            }

            if let gestureIndicator {
                VStack(spacing: 8) {
                    Image(systemName: gestureIndicator.icon)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                    ProgressView(value: gestureIndicator.value)
                        .tint(EstadioTheme.liveRed)
                        .frame(width: 90)
                }
                .padding(14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                .transition(.opacity)
            }

            if let failoverBannerText {
                VStack {
                    Text(failoverBannerText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(EstadioTheme.liveRed.opacity(0.9), in: Capsule())
                        .padding(.top, 70)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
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
                        activeChannelID: request.xtreamChannel?.streamID ?? -1,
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
            if primaryController.state == .idle {
                startPrimaryStream(source: currentSource)
            }
            scheduleHUDHide()
        }
        .onChange(of: request.id) {
            currentSource = request.source
            triedBackupIDs = []
            tdtOptionIndex = 0
            startPrimaryStream(source: request.source)
        }
        .onChange(of: primaryController.state) { _, newState in
            if case .failed = newState {
                attemptBackupFailover()
            }
        }
        .onDisappear {
            hudHideTask?.cancel()
            secondaryController.stop()
        }
    }

    // MARK: - Capas de Vídeo + Gestos

    private func singleVideoLayer(controller: StreamPlayerController, channelName: String) -> some View {
        GeometryReader { geo in
            ZStack {
                if primaryController.isRadioMode || isTDTRadio {
                    VStack(spacing: 14) {
                        Image(systemName: "headphones.circle.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(EstadioTheme.liveRed)
                        Text(isTDTRadio ? "Radio en Directo" : "Modo Radio Activo")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text("\(channelName) • Puedes bloquear la pantalla")
                            .font(.subheadline)
                            .foregroundStyle(EstadioTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EstadioTheme.background)
                } else {
                    NativeVideoPlayerView(
                        player: controller.player,
                        videoGravity: videoGravity,
                        allowsPiP: !isMultiview,
                        onReadyForDisplayChange: { ready in
                            controller.isVideoReadyForDisplay = ready
                        }
                    )
                    .ignoresSafeArea()
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isAspectFill.toggle()
                }
            }
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showHUD.toggle()
                }
                if showHUD { scheduleHUDHide() }
            }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { value in
                        handleVerticalDrag(value: value, width: geo.size.width, height: geo.size.height)
                    }
                    .onEnded { value in
                        dragStartValue = nil
                        withAnimation(.easeOut(duration: 0.25)) {
                            gestureIndicator = nil
                        }
                        handleHorizontalSwipe(value: value)
                    }
            )

            statusOverlay(
                for: controller.state,
                isVideoReady: controller.isVideoReadyForDisplay || primaryController.isRadioMode || isTDTRadio,
                channelName: channelName
            )
        }
    }

    private func handleHorizontalSwipe(value: DragGesture.Value) {
        let dx = value.translation.width
        let dy = value.translation.height
        guard abs(dx) > 80, abs(dx) > abs(dy) * 1.5, let prev = previousChannel else { return }
        switchPrimaryChannel(to: prev)
        scheduleHUDHide()
    }

    private func handleVerticalDrag(value: DragGesture.Value, width: CGFloat, height: CGFloat) {
        guard abs(value.translation.height) > abs(value.translation.width) else { return }
        let isLeftSide = value.startLocation.x < width * 0.5
        let delta = Double(-value.translation.height / max(height * 0.65, 200))

        if isLeftSide {
            let base = dragStartValue ?? Double(SystemDeviceControls.currentBrightness)
            if dragStartValue == nil { dragStartValue = base }
            let next = min(max(base + delta, 0.05), 1.0)
            SystemDeviceControls.setBrightness(CGFloat(next))
            gestureIndicator = ("sun.max.fill", next)
        } else {
            let base = dragStartValue ?? Double(AVAudioSession.sharedInstance().outputVolume)
            if dragStartValue == nil { dragStartValue = base }
            let next = min(max(base + delta, 0.0), 1.0)
            SystemDeviceControls.setSystemVolume(Float(next))
            gestureIndicator = ("speaker.wave.2.fill", next)
        }
    }

    private var multiviewContent: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let layout = isLandscape ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))

            layout {
                if case .xtream(let ch, _) = currentSource {
                    multiviewPane(
                        controller: primaryController,
                        channel: ch,
                        isAudioActive: audioFocusOnPrimary,
                        label: "PANTALLA 1"
                    ) {
                        audioFocusOnPrimary = true
                        updateAudioMuteState()
                    }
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
                allowsPiP: false,
                onReadyForDisplayChange: { ready in
                    controller.isVideoReadyForDisplay = ready
                }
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

            statusOverlay(
                for: controller.state,
                isVideoReady: controller.isVideoReadyForDisplay,
                channelName: channel.name
            )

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
    private func statusOverlay(
        for state: StreamPlayerController.PlaybackState,
        isVideoReady: Bool,
        channelName: String
    ) -> some View {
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
                    startPrimaryStream(source: currentSource)
                }
                .buttonStyle(.borderedProminent)
                .tint(EstadioTheme.liveRed)
            }
            .padding(20)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
        case .playing where !isVideoReady:
            VStack(spacing: 10) {
                ProgressView()
                    .tint(.white)
                Text("Sincronizando imagen HD…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(14)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        case .idle, .playing:
            EmptyView()
        }
    }

    // MARK: - HUD Deportivo

    private var hudOverlay: some View {
        VStack {
            HStack(spacing: 10) {
                Button {
                    secondaryController.stop()
                    onMinimize()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Minimizar reproductor")

                ChannelLogoView(url: currentLogoURL, name: currentDisplayName)
                    .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(currentDisplayName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(isCatchupActive ? "CATCH-UP" : "EN VIVO")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(isCatchupActive ? EstadioTheme.gold : EstadioTheme.liveRed, in: Capsule())
                    }
                    if let radioName = primaryController.activeRadioOverlayName {
                        Text("Audio Radio: \(radioName)")
                            .font(.caption)
                            .foregroundStyle(EstadioTheme.gold)
                            .lineLimit(1)
                    } else if let title = currentProgramTitle {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 4)

                if let prev = previousChannel {
                    Button {
                        switchPrimaryChannel(to: prev)
                        scheduleHUDHide()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Último canal")
                }

                AirPlayRouteButton()
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
                    .accessibilityLabel("AirPlay")

                Menu {
                    if !isTDTRadio && !tdtStore.sportsRadios.isEmpty {
                        Menu("Radio sobre el partido") {
                            Button {
                                primaryController.setRadioOverlay(name: nil, url: nil)
                            } label: {
                                if primaryController.activeRadioOverlayName == nil {
                                    Label("Audio original de TV", systemImage: "checkmark")
                                } else {
                                    Text("Audio original de TV")
                                }
                            }
                            ForEach(tdtStore.sportsRadios) { radio in
                                Button {
                                    primaryController.setRadioOverlay(name: radio.name, url: radio.primaryURL)
                                } label: {
                                    if primaryController.activeRadioOverlayName == radio.name {
                                        Label(radio.name, systemImage: "checkmark")
                                    } else {
                                        Text(radio.name)
                                    }
                                }
                            }
                        }
                    }

                    if !primaryController.audioTracks.isEmpty {
                        Menu("Pista de audio") {
                            ForEach(primaryController.audioTracks) { track in
                                Button {
                                    primaryController.selectAudioTrack(id: track.id)
                                } label: {
                                    if primaryController.selectedAudioTrackID == track.id {
                                        Label(track.title, systemImage: "checkmark")
                                    } else {
                                        Text(track.title)
                                    }
                                }
                            }
                        }
                    }

                    if !primaryController.subtitleTracks.isEmpty {
                        Menu("Subtítulos") {
                            Button {
                                primaryController.selectSubtitleTrack(id: nil)
                            } label: {
                                if primaryController.selectedSubtitleTrackID == nil {
                                    Label("Desactivados", systemImage: "checkmark")
                                } else {
                                    Text("Desactivados")
                                }
                            }
                            ForEach(primaryController.subtitleTracks) { track in
                                Button {
                                    primaryController.selectSubtitleTrack(id: track.id)
                                } label: {
                                    if primaryController.selectedSubtitleTrackID == track.id {
                                        Label(track.title, systemImage: "checkmark")
                                    } else {
                                        Text(track.title)
                                    }
                                }
                            }
                        }
                    }

                    Menu("Temporizador de apagado") {
                        if case .xtream(let xtreamCh, _) = currentSource,
                           let current = store.currentProgram(for: xtreamCh.streamID), current.end > .now {
                            Button("Al terminar este partido") {
                                primaryController.setSleepTimer(until: current.end) { onClose() }
                            }
                        }
                        Button("En 30 minutos") {
                            primaryController.setSleepTimer(until: .now.addingTimeInterval(30 * 60)) { onClose() }
                        }
                        Button("En 60 minutos") {
                            primaryController.setSleepTimer(until: .now.addingTimeInterval(60 * 60)) { onClose() }
                        }
                        if primaryController.sleepTimerTargetDate != nil {
                            Button("Desactivar temporizador", role: .destructive) {
                                primaryController.setSleepTimer(until: nil) {}
                            }
                        }
                    }

                    Menu("Sincronización (Delay)") {
                        ForEach([0.0, 5.0, 10.0, 20.0], id: \.self) { seconds in
                            Button {
                                primaryController.applyLiveDelay(seconds: seconds)
                            } label: {
                                let label = seconds == 0 ? "Directo real (0 s)" : "Retrasar +\(Int(seconds)) s"
                                if primaryController.liveDelaySeconds == seconds {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        primaryController.isRadioMode.toggle()
                        primaryController.updateNowPlaying(
                            channelName: currentDisplayName,
                            programTitle: currentProgramTitle,
                            artworkURL: currentLogoURL
                        )
                    } label: {
                        Label(
                            primaryController.isRadioMode ? "Salir de Modo Radio" : "Modo Radio (solo audio)",
                            systemImage: "headphones"
                        )
                    }

                    Button {
                        isAspectFill.toggle()
                    } label: {
                        Label(
                            isAspectFill ? "Ajustar imagen" : "Rellenar pantalla",
                            systemImage: isAspectFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                        )
                    }

                    if case .xtream(let xtreamCh, _) = currentSource {
                        Button {
                            let title = store.currentProgram(for: xtreamCh.streamID)?.title
                            store.addMomentBookmark(channel: xtreamCh, programTitle: title)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                failoverBannerText = "Momento guardado • \(Date.now.formatted(date: .omitted, time: .standard))"
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(2.5))
                                await MainActor.run {
                                    withAnimation { failoverBannerText = nil }
                                }
                            }
                        } label: {
                            Label("Guardar momento", systemImage: "bookmark")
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
                        } label: {
                            Label(isMultiview ? "Salir de Multivista" : "Multivista 2x", systemImage: "rectangle.split.2x1")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Opciones del reproductor")

                if case .xtream = currentSource {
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

            HStack(spacing: 12) {
                Button {
                    stepChannel(offset: -1)
                } label: {
                    Label("Anterior", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                RoundedRectangle(cornerRadius: 2)
                    .fill(isCatchupActive ? EstadioTheme.gold : EstadioTheme.liveRed)
                    .frame(maxWidth: .infinity, maxHeight: 3)

                Button {
                    stepChannel(offset: 1)
                } label: {
                    Label("Siguiente", systemImage: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize()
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

    private func startPrimaryStream(source: PlaybackSource) {
        switch source {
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

    private func attemptBackupFailover() {
        switch currentSource {
        case .xtream(let channel, _):
            triedBackupIDs.insert(channel.streamID)
            let backups = store.backupChannels(for: channel)
            guard let nextBackup = backups.first(where: { !triedBackupIDs.contains($0.streamID) }) else {
                return
            }
            triedBackupIDs.insert(nextBackup.streamID)
            withAnimation(.easeInOut(duration: 0.25)) {
                failoverBannerText = "Canal sin señal • Saltando a espejo: \(nextBackup.name)"
            }
            switchPrimaryChannel(to: nextBackup)
            Task {
                try? await Task.sleep(for: .seconds(4))
                await MainActor.run {
                    withAnimation { failoverBannerText = nil }
                }
            }
        case .tdt(let channel):
            let nextIndex = tdtOptionIndex + 1
            guard nextIndex < channel.streamURLs.count else { return }
            tdtOptionIndex = nextIndex
            withAnimation(.easeInOut(duration: 0.25)) {
                failoverBannerText = "Probando fuente alternativa \(nextIndex + 1)…"
            }
            startPrimaryStream(source: currentSource)
            Task {
                try? await Task.sleep(for: .seconds(3))
                await MainActor.run {
                    withAnimation { failoverBannerText = nil }
                }
            }
        }
    }

    private func switchPrimaryChannel(to channel: LiveChannel) {
        currentSource = .xtream(channel, catchup: nil)
        startPrimaryStream(source: currentSource)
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
        switch currentSource {
        case .xtream(let ch, _):
            let list = zappingList
            guard !list.isEmpty,
                  let currentIndex = list.firstIndex(where: { $0.streamID == ch.streamID }) else {
                return
            }
            let nextIndex = (currentIndex + offset + list.count) % list.count
            switchPrimaryChannel(to: list[nextIndex])
            scheduleHUDHide()

        case .tdt(let ch):
            let list = (ch.isRadio ? tdtStore.radioChannels : tdtStore.tvChannels).filter { !$0.isWebOnly }
            guard !list.isEmpty,
                  let currentIndex = list.firstIndex(where: { $0.id == ch.id }) else {
                return
            }
            let nextIndex = (currentIndex + offset + list.count) % list.count
            tdtOptionIndex = 0
            currentSource = .tdt(list[nextIndex])
            startPrimaryStream(source: currentSource)
            scheduleHUDHide()
        }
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
