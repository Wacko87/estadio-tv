import SwiftUI
import EstadioCore

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case live = "En Directo"
    case epg = "Guía EPG"
    case favorites = "Favoritos"
    case settings = "Ajustes"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .live: "tv.fill"
        case .epg: "calendar.day.timeline.left"
        case .favorites: "star.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct RootView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var activeSection: AppSection = .live
    @State private var selectedCategoryID: String?
    @State private var playbackRequest: PlaybackRequest?
    @State private var isPlayerMinimized = false
    @State private var playerController = StreamPlayerController()
    @State private var showingServerSetup = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if horizontalSizeClass == .regular {
                    iPadLayout
                } else {
                    iPhoneLayout
                }
            }
            .tint(EstadioTheme.liveRed)

            if let playbackRequest, isPlayerMinimized {
                MiniPlayerView(
                    channel: playbackRequest.channel,
                    controller: playerController,
                    onExpand: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                            isPlayerMinimized = false
                        }
                    },
                    onClose: {
                        playerController.stop()
                        LiveActivityManager.endCurrent()
                        self.playbackRequest = nil
                        isPlayerMinimized = false
                    }
                )
                .frame(maxWidth: horizontalSizeClass == .regular ? 360 : .infinity)
                .padding(.horizontal, 12)
                .padding(.bottom, horizontalSizeClass == .regular ? 18 : 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let playbackRequest, !isPlayerMinimized {
                PlayerSheetView(
                    request: playbackRequest,
                    primaryController: playerController,
                    onMinimize: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                            isPlayerMinimized = true
                        }
                    },
                    onClose: {
                        playerController.stop()
                        LiveActivityManager.endCurrent()
                        self.playbackRequest = nil
                        isPlayerMinimized = false
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .sheet(isPresented: $showingServerSetup) {
            ServerFormSheet()
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    private func openChannel(_ channel: LiveChannel, catchup: EPGProgram? = nil) {
        let newReq = PlaybackRequest(channel: channel, catchupProgram: catchup)
        if playbackRequest?.id != newReq.id {
            playerController.stop()
        }
        playbackRequest = newReq
        LiveActivityManager.startOrUpdate(channel: channel, program: catchup ?? store.currentProgram(for: channel.streamID))
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isPlayerMinimized = false
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "estadiotv",
              url.host == "channel",
              let idString = url.pathComponents.dropFirst().first,
              let streamID = Int(idString),
              let channel = store.channels.first(where: { $0.streamID == streamID }) else {
            return
        }
        openChannel(channel)
    }

    private var iPhoneLayout: some View {
        TabView(selection: $activeSection) {
            NavigationStack {
                LiveTVView(
                    selectedCategoryID: $selectedCategoryID,
                    onPlayChannel: { openChannel($0) },
                    onOpenServerSetup: { showingServerSetup = true }
                )
            }
            .tabItem {
                Label(AppSection.live.rawValue, systemImage: AppSection.live.systemImage)
            }
            .tag(AppSection.live)

            NavigationStack {
                EPGGuideView(
                    onPlayChannel: { openChannel($0) },
                    onPlayCatchup: { channel, program in
                        openChannel(channel, catchup: program)
                    }
                )
            }
            .tabItem {
                Label(AppSection.epg.rawValue, systemImage: AppSection.epg.systemImage)
            }
            .tag(AppSection.epg)

            NavigationStack {
                FavoritesView(onPlayChannel: { openChannel($0) })
            }
            .tabItem {
                Label(AppSection.favorites.rawValue, systemImage: AppSection.favorites.systemImage)
            }
            .tag(AppSection.favorites)

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label(AppSection.settings.rawValue, systemImage: AppSection.settings.systemImage)
            }
            .tag(AppSection.settings)
        }
    }

    private var iPadLayout: some View {
        NavigationSplitView {
            List {
                Section("Estadio TV") {
                    ForEach(AppSection.allCases) { section in
                        Button {
                            activeSection = section
                            if section != .live {
                                selectedCategoryID = nil
                            }
                        } label: {
                            Label(section.rawValue, systemImage: section.systemImage)
                                .foregroundStyle(activeSection == section ? EstadioTheme.liveRed : EstadioTheme.textPrimary)
                        }
                        .listRowBackground(activeSection == section ? EstadioTheme.liveRed.opacity(0.15) : Color.clear)
                    }
                }

                if !store.visibleCategories.isEmpty {
                    Section("Categorías") {
                        Button("Todos los canales") {
                            activeSection = .live
                            selectedCategoryID = nil
                        }
                        .foregroundStyle(activeSection == .live && selectedCategoryID == nil ? EstadioTheme.liveRed : EstadioTheme.textPrimary)

                        ForEach(store.visibleCategories) { category in
                            Button(category.name) {
                                activeSection = .live
                                selectedCategoryID = category.id
                            }
                            .foregroundStyle(activeSection == .live && selectedCategoryID == category.id ? EstadioTheme.liveRed : EstadioTheme.textPrimary)
                        }
                    }
                }
            }
            .navigationTitle("Estadio TV")
        } detail: {
            NavigationStack {
                switch activeSection {
                case .live:
                    LiveTVView(
                        selectedCategoryID: $selectedCategoryID,
                        onPlayChannel: { openChannel($0) },
                        onOpenServerSetup: { showingServerSetup = true }
                    )
                case .epg:
                    EPGGuideView(
                        onPlayChannel: { openChannel($0) },
                        onPlayCatchup: { channel, program in
                            openChannel(channel, catchup: program)
                        }
                    )
                case .favorites:
                    FavoritesView(onPlayChannel: { openChannel($0) })
                case .settings:
                    SettingsView()
                }
            }
        }
    }
}
