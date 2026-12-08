import SwiftUI
import EstadioCore

struct QuickZappingDrawer: View {
    let channels: [LiveChannel]
    let favoriteIDs: Set<Int>
    let activeChannelID: Int
    let secondaryChannelID: Int?
    let currentProgramFor: (Int) -> EPGProgram?
    let isSelectingSecondary: Bool
    let onSelectChannel: (LiveChannel) -> Void
    let onClose: () -> Void

    @State private var showFavoritesOnly = false

    private var displayedChannels: [LiveChannel] {
        guard showFavoritesOnly else { return channels }
        return channels.filter { favoriteIDs.contains($0.streamID) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isSelectingSecondary ? "Elegir Pantalla 2" : "Zapping Rápido")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(displayedChannels.count) canales")
                        .font(.caption)
                        .foregroundStyle(EstadioTheme.textSecondary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Cerrar zapping")
            }
            .padding(14)

            Picker("Filtro", selection: $showFavoritesOnly) {
                Text("Todos").tag(false)
                Text("Favoritos").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            Divider().overlay(EstadioTheme.border)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(displayedChannels) { channel in
                        let isPrimary = channel.streamID == activeChannelID
                        let isSecondary = channel.streamID == secondaryChannelID
                        Button {
                            onSelectChannel(channel)
                        } label: {
                            HStack(spacing: 10) {
                                ChannelLogoView(urlString: channel.iconURL, name: channel.name)
                                    .scaleEffect(0.85)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(channel.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)

                                        if isPrimary {
                                            Circle()
                                                .fill(EstadioTheme.liveRed)
                                                .frame(width: 7, height: 7)
                                        } else if isSecondary {
                                            Text("2")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(EstadioTheme.gold, in: Capsule())
                                        }
                                    }

                                    Text(currentProgramFor(channel.streamID)?.title ?? "En directo")
                                        .font(.caption)
                                        .foregroundStyle(EstadioTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(
                                (isPrimary || isSecondary) ? EstadioTheme.liveRed.opacity(0.22) : Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
            }
        }
        .frame(width: 310)
        .background(.ultraThinMaterial.opacity(0.95))
        .background(Color.black.opacity(0.65))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(EstadioTheme.border)
                .frame(width: 1)
        }
    }
}
