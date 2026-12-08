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
                List {
                    if !store.recentChannels.isEmpty {
                        Section("Vistos recientemente") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(store.recentChannels) { channel in
                                        Button {
                                            onPlayChannel(channel)
                                        } label: {
                                            VStack(spacing: 8) {
                                                ChannelLogoView(url: channel.safeIconURL, name: channel.name)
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
                                .padding(.vertical, 4)
                            }
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                    }

                    if !store.momentBookmarks.isEmpty {
                        Section("Momentos guardados") {
                            ForEach(store.momentBookmarks) { moment in
                                HStack(spacing: 12) {
                                    Image(systemName: "bookmark.fill")
                                        .foregroundStyle(EstadioTheme.gold)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(moment.channelName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(EstadioTheme.textPrimary)
                                        Text("\(moment.timestamp.formatted(date: .omitted, time: .standard)) • \(moment.programTitle ?? "Directo")")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(EstadioTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let channel = store.channels.first(where: { $0.streamID == moment.streamID }) {
                                        Button {
                                            onPlayChannel(channel)
                                        } label: {
                                            Image(systemName: "play.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(EstadioTheme.liveRed)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                                .listRowBackground(EstadioTheme.surface)
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    store.removeMomentBookmark(id: store.momentBookmarks[idx].id)
                                }
                            }
                        }
                    }

                    if !store.favoriteChannels.isEmpty {
                        Section("Canales favoritos") {
                            ForEach(store.favoriteChannels) { channel in
                                ChannelCardView(
                                    channel: channel,
                                    currentProgram: store.currentProgram(for: channel.streamID),
                                    isFavorite: true,
                                    onPlay: { onPlayChannel(channel) },
                                    onToggleFavorite: { store.toggleFavorite(streamID: channel.streamID) }
                                )
                                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            }
                            .onMove { source, destination in
                                store.moveFavorites(from: source, to: destination)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("Favoritos")
        .toolbar {
            if store.favoriteChannels.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
    }
}
