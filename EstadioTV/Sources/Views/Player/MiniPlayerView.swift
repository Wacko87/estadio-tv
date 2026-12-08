import SwiftUI
import AVFoundation
import EstadioCore

struct MiniPlayerView: View {
    let channel: LiveChannel
    let controller: StreamPlayerController
    let onExpand: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                NativeVideoPlayerView(
                    player: controller.player,
                    videoGravity: .resizeAspectFill,
                    allowsPiP: true,
                    onReadyForDisplayChange: { ready in
                        controller.isVideoReadyForDisplay = ready
                    }
                )
                .frame(width: 128, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if !controller.isVideoReadyForDisplay {
                    ProgressView()
                        .tint(.white)
                }
            }
            .onTapGesture(perform: onExpand)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(EstadioTheme.liveRed)
                        .frame(width: 6, height: 6)
                    Text("EN VIVO")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(EstadioTheme.liveRed)
                }
                Text(channel.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onExpand)

            Spacer(minLength: 4)

            Button(action: onExpand) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("Ampliar reproductor")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("Cerrar canal")
        }
        .padding(8)
        .background(.ultraThinMaterial)
        .background(EstadioTheme.surface.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(EstadioTheme.border, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }
}
