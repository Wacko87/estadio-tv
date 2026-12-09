import SwiftUI
import SafariServices

struct InAppWebPlayerSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let safari = SFSafariViewController(url: url, configuration: config)
        safari.preferredBarTintColor = UIColor(red: 0.035, green: 0.043, blue: 0.059, alpha: 1.0)
        safari.preferredControlTintColor = UIColor(red: 0.863, green: 0.149, blue: 0.149, alpha: 1.0)
        safari.dismissButtonStyle = .close
        return safari
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
