import UIKit
import MediaPlayer

@MainActor
enum SystemDeviceControls {
    static var currentBrightness: CGFloat {
        activeScreen?.brightness ?? 0.5
    }

    static func setBrightness(_ value: CGFloat) {
        activeScreen?.brightness = min(max(value, 0.05), 1.0)
    }

    static func setSystemVolume(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        let volumeView = MPVolumeView(frame: .zero)
        if let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                slider.value = clamped
            }
        }
    }

    private static var activeScreen: UIScreen? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen
    }
}
