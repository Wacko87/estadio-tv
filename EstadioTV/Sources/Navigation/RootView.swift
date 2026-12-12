import SwiftUI
import EstadioCore

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case live = "En Directo"
    case tdt = "TDT España"
    case epg = "Guía EPG"
    case favorites = "Favoritos"
    case settings = "Ajustes"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .live: "tv.fill"
        case .tdt: "antenna.radiowaves.left.and.right"
        case .epg: "calendar.day.timeline.left"
        case .favorites: "star.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct RootView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(TDTStore.self) private var tdtStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    @State private var activeSection: AppSection = .live
    @State private var selectedCategoryID: String?
    @State private var playbackSession = PlaybackSession()
    @State private var showingServerSetup = false

    private let playerTransitionAnimation: Animation = .spring(response: 0.32, dampingFraction: 0.88)

    private var webMinimizedBinding: Binding<Bool> {
        Binding(
            get: { playbackSession.isMinimized },
            set: { minimized in
                withAnimation(playerTransitionAnimation) {
                    playbackSession.setWebMinimized(minimized)
                }
            }
        )
    }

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

            if let playbackRequest = playbackSession.nativeRequest, playbackSession.isMinimized {
                MiniPlayerView(
                    channelName: playbackRequest.displayName,
                    controller: playbackSession.playerController,
                    onExpand: {
                        withAnimation(playerTransitionAnimation) {
                            playbackSession.expand()
                        }
                    },
                    onClose: {
                        playbackSession.close()
                    }
                )
                .frame(maxWidth: horizontalSizeClass == .regular ? 360 : .infinity)
                .padding(.horizontal, 12)
                .padding(.bottom, horizontalSizeClass == .regular ? 18 : 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let playbackRequest = playbackSession.nativeRequest, !playbackSession.isMinimized {
                PlayerSheetView(
                    request: playbackRequest,
                    primaryController: playbackSession.playerController,
                    onMinimize: {
                        withAnimation(playerTransitionAnimation) {
                            playbackSession.minimize()
                        }
                    },
                    onClose: {
                        playbackSession.close()
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
            }

            if let webChannel = playbackSession.webTarget {
                InAppWebPlayerSheet(
                    channel: webChannel.channel,
                    url: webChannel.url,
                    isMinimized: webMinimizedBinding,
                    onClose: {
                        playbackSession.close()
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(playbackSession.isMinimized ? 5 : 10)
            }
        }
        .sheet(isPresented: $showingServerSetup) {
            ServerFormSheet()
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .task {
            await tdtStore.loadIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await tdtStore.loadIfNeeded() }
            }
        }
    }

    private func openChannel(_ channel: LiveChannel, catchup: EPGProgram? = nil) {
        withAnimation(playerTransitionAnimation) {
            playbackSession.play(
                channel: channel,
                catchup: catchup,
                currentProgram: store.currentProgram(for: channel.streamID)
            )
        }
    }

    private func openTDTChannel(_ channel: TDTChannel) {
        withAnimation(playerTransitionAnimation) {
            playbackSession.play(tdtChannel: channel)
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
                TDTView(onPlayTDT: { openTDTChannel($0) })
            }
            .tabItem {
                Label(AppSection.tdt.rawValue, systemImage: AppSection.tdt.systemImage)
            }
            .tag(AppSection.tdt)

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
                case .tdt:
                    TDTView(onPlayTDT: { openTDTChannel($0) })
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
