import SwiftUI
import EstadioCore

struct FavoritesView: View {
    @Environment(LibraryStore.self) private var store
    let onPlayChannel: (LiveChannel) -> Void

    var body: some View {
        Group {
            if store.favoriteChannels.isEmpty && store.recentChannels.isEmpty {
                ContentUnavailableView(
                    "Sin favoritos todavía",
                    systemImage: "star.slash",
                    description: Text("Marca tus canales de deportes favoritos con la estrella para tenerlos siempre a mano.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if !store.recentChannels.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Vistos recientemente")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(EstadioTheme.textPrimary)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(store.recentChannels) { channel in
                                            Button {
                                                onPlayChannel(channel)
                                            } label: {
                                                VStack(spacing: 8) {
                                                    ChannelLogoView(urlString: channel.iconURL, name: channel.name)
                                                    Text(channel.name)
                                                        .font(.caption.weight(.medium))
                                                        .foregroundStyle(EstadioTheme.textPrimary)
                                                        .lineLimit(1)
                                                }
                                                .frame(width: 92)
                                                .padding(10)
                                                .background(EstadioTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 12)
                                                        .stroke(EstadioTheme.border, lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }

                        if !store.favoriteChannels.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Canales favoritos")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(EstadioTheme.textPrimary)

                                ForEach(store.favoriteChannels) { channel in
                                    ChannelCardView(
                                        channel: channel,
                                        currentProgram: store.currentProgram(for: channel.streamID),
                                        isFavorite: true,
                                        onPlay: { onPlayChannel(channel) },
                                        onToggleFavorite: { store.toggleFavorite(streamID: channel.streamID) }
                                    )
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("Favoritos")
    }
}
