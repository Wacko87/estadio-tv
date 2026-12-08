import SwiftUI
import AVKit

struct NativeVideoPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity
    let allowsPiP: Bool
    var onReadyForDisplayChange: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(onReadyForDisplayChange: onReadyForDisplayChange)
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = false
        controller.videoGravity = videoGravity
        controller.allowsPictureInPicturePlayback = allowsPiP
        controller.canStartPictureInPictureAutomaticallyFromInline = allowsPiP
        controller.view.backgroundColor = .black
        context.coordinator.observe(controller)
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        context.coordinator.onReadyForDisplayChange = onReadyForDisplayChange
        if uiViewController.player !== player {
            uiViewController.player = player
        }
        if uiViewController.videoGravity != videoGravity {
            uiViewController.videoGravity = videoGravity
        }
        uiViewController.allowsPictureInPicturePlayback = allowsPiP
    }

    @MainActor
    final class Coordinator {
        var onReadyForDisplayChange: ((Bool) -> Void)?
        private var observation: NSKeyValueObservation?

        init(onReadyForDisplayChange: ((Bool) -> Void)?) {
            self.onReadyForDisplayChange = onReadyForDisplayChange
        }

        func observe(_ controller: AVPlayerViewController) {
            observation = controller.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, change in
                let ready = change.newValue ?? false
                Task { @MainActor [weak self] in
                    self?.onReadyForDisplayChange?(ready)
                }
            }
        }
    }
}

struct AirPlayRouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = UIColor(red: 0.863, green: 0.149, blue: 0.149, alpha: 1.0)
        picker.prioritizesVideoDevices = true
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
