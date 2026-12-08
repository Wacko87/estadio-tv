import SwiftUI
import EstadioCore

struct LiveTVView: View {
    @Environment(LibraryStore.self) private var store
    @Binding var selectedCategoryID: String?
    let onPlayChannel: (LiveChannel) -> Void
    let onOpenServerSetup: () -> Void

    @State private var searchText = ""

    private var filteredChannels: [LiveChannel] {
        store.visibleChannels.filter { channel in
            let matchesCategory = selectedCategoryID == nil || channel.categoryID == selectedCategoryID
            let matchesSearch = searchText.isEmpty || channel.name.localizedCaseInsensitiveContains(searchText)
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        Group {
            if store.servers.isEmpty {
                emptyServerState
            } else if store.isLoading && store.channels.isEmpty {
                ProgressView("Cargando canales en directo…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                channelListContent
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("En Directo")
        .searchable(text: $searchText, prompt: "Buscar canal o deporte")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await store.refreshActiveServer() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(store.isLoading || store.activeServer == nil)
                .accessibilityLabel("Actualizar canales")
            }
        }
        .task {
            if store.channels.isEmpty && store.activeServer != nil && !store.isLoading {
                await store.refreshActiveServer()
            }
        }
    }

    private var channelListContent: some View {
        ScrollView {
            LazyVStack(spacing: 12, pinnedViews: [.sectionHeaders]) {
                if let error = store.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EstadioTheme.liveRed.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                }

                Section {
                    if filteredChannels.isEmpty {
                        ContentUnavailableView(
                            "Sin canales",
                            systemImage: "tv.slash",
                            description: Text("No hay canales que coincidan con el filtro actual.")
                        )
                        .padding(.top, 32)
                    } else {
                        ForEach(filteredChannels) { channel in
                            ChannelCardView(
                                channel: channel,
                                currentProgram: store.currentProgram(for: channel.streamID),
                                isFavorite: store.favoriteStreamIDs.contains(channel.streamID),
                                onPlay: { onPlayChannel(channel) },
                                onToggleFavorite: { store.toggleFavorite(streamID: channel.streamID) }
                            )
                            .task {
                                if store.epgByStreamID[channel.streamID] == nil {
                                    await store.loadShortEPG(for: channel.streamID)
                                }
                            }
                        }
                    }
                } header: {
                    categoryStrip
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable {
            await store.refreshActiveServer()
        }
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                CategoryChip(
                    title: "Todos",
                    isSelected: selectedCategoryID == nil
                ) {
                    selectedCategoryID = nil
                }

                ForEach(store.visibleCategories) { category in
                    CategoryChip(
                        title: category.name,
                        isSelected: selectedCategoryID == category.id
                    ) {
                        selectedCategoryID = category.id
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(EstadioTheme.background.opacity(0.95))
    }

    private var emptyServerState: some View {
        ContentUnavailableView {
            Label("Conecta tu servidor Xtream", systemImage: "sportscourt.fill")
        } description: {
            Text("Añade tu servidor Xtream Codes para cargar canales de deportes y televisión en directo.")
        } actions: {
            Button("Añadir servidor", action: onOpenServerSetup)
                .buttonStyle(.borderedProminent)
                .tint(EstadioTheme.liveRed)
        }
    }
}

private struct CategoryChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? .white : EstadioTheme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    isSelected ? EstadioTheme.liveRed : EstadioTheme.surface,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.clear : EstadioTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
