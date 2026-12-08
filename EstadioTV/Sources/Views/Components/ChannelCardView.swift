import SwiftUI
import EstadioCore

struct ChannelCardView: View {
    let channel: LiveChannel
    let currentProgram: EPGProgram?
    let isFavorite: Bool
    let onPlay: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onPlay) {
                HStack(spacing: 12) {
                    ChannelLogoView(url: channel.safeIconURL, name: channel.name)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(channel.name)
                                .font(.headline)
                                .foregroundStyle(EstadioTheme.textPrimary)
                                .lineLimit(1)

                            if currentProgram?.isLive() == true {
                                Text("EN VIVO")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(EstadioTheme.liveRed, in: Capsule())
                            }
                        }

                        if let program = currentProgram {
                            Text(program.title)
                                .font(.subheadline)
                                .foregroundStyle(EstadioTheme.textSecondary)
                                .lineLimit(1)

                            ProgressView(value: program.progress())
                                .tint(EstadioTheme.liveRed)
                                .scaleEffect(y: 0.75, anchor: .center)
                        } else {
                            Text("Emisión en directo")
                                .font(.subheadline)
                                .foregroundStyle(EstadioTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isFavorite ? EstadioTheme.gold : EstadioTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isFavorite)
            .accessibilityLabel(isFavorite ? "Quitar de favoritos" : "Añadir a favoritos")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(EstadioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(EstadioTheme.border, lineWidth: 1)
        )
    }
}

struct ChannelLogoView: View {
    let url: URL?
    let name: String

    init(url: URL?, name: String) {
        self.url = url
        self.name = name
    }

    init(urlString: String?, name: String) {
        if let urlString,
           let components = URLComponents(string: urlString),
           let scheme = components.scheme?.lowercased(),
           scheme == "https" || scheme == "http",
           let host = components.host,
           !host.isEmpty {
            self.url = components.url
        } else {
            self.url = nil
        }
        self.name = name
    }

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                    default:
                        fallbackBadge
                    }
                }
            } else {
                fallbackBadge
            }
        }
        .frame(width: 54, height: 54)
        .background(EstadioTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var fallbackBadge: some View {
        Text(String(name.prefix(2)).uppercased())
            .font(.subheadline.weight(.bold))
            .foregroundStyle(EstadioTheme.textSecondary)
    }
}
