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

    @State private var session: StreamSessionEngine

    @State private var showHUD = true
    @State private var showZappingDrawer = false
    @State private var selectingForSecondary = false
    @State private var isAspectFill = false
    @State private var hudHideTask: Task<Void, Never>?

    @State private var gestureIndicator: (icon: String, value: Double)?
    @State private var dragStartValue: Double?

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
        _session = State(
            initialValue: StreamSessionEngine(
                initialSource: request.source,
                primaryController: primaryController
            )
        )
    }

    private var currentSource: PlaybackSource { session.currentSource }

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

            if session.isMultiview {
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

            if let failoverBannerText = session.bannerText {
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
                        secondaryChannelID: session.secondaryChannel?.streamID,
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
                session.startPrimaryStream(store: store, tdtStore: tdtStore)
            }
            scheduleHUDHide()
        }
        .onChange(of: request.id) {
            session.load(source: request.source, store: store, tdtStore: tdtStore)
        }
        .onChange(of: primaryController.state) { _, newState in
            if case .failed = newState {
                session.attemptFailover(store: store, tdtStore: tdtStore)
            }
        }
        .onDisappear {
            hudHideTask?.cancel()
            session.stopSecondary()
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
                        allowsPiP: !session.isMultiview,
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
                        isAudioActive: session.audioFocusOnPrimary,
                        label: "PANTALLA 1"
                    ) {
                        session.setAudioFocus(onPrimary: true)
                    }
                }

                if let secondaryChannel = session.secondaryChannel {
                    multiviewPane(
                        controller: session.secondaryController,
                        channel: secondaryChannel,
                        isAudioActive: !session.audioFocusOnPrimary,
                        label: "PANTALLA 2"
                    ) {
                        session.setAudioFocus(onPrimary: false)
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
                    session.startPrimaryStream(store: store, tdtStore: tdtStore)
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
                    session.stopSecondary()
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
                                session.showBanner(
                                    "Momento guardado • \(Date.now.formatted(date: .omitted, time: .standard))",
                                    duration: .seconds(2.5)
                                )
                            }
                        } label: {
                            Label("Guardar momento", systemImage: "bookmark")
                        }
                    }

                    if horizontalSizeClass == .regular {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if session.toggleMultiview() {
                                    selectingForSecondary = true
                                    showZappingDrawer = true
                                }
                            }
                        } label: {
                            Label(session.isMultiview ? "Salir de Multivista" : "Multivista 2x", systemImage: "rectangle.split.2x1")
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

    private func switchPrimaryChannel(to channel: LiveChannel) {
        session.switchPrimaryChannel(to: channel, store: store, tdtStore: tdtStore)
    }

    private func switchSecondaryChannel(to channel: LiveChannel) {
        session.switchSecondaryChannel(to: channel, store: store)
    }

    private func stepChannel(offset: Int) {
        if session.stepChannel(offset: offset, xtreamList: zappingList, store: store, tdtStore: tdtStore) {
            scheduleHUDHide()
        }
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
