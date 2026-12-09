import SwiftUI
import WebKit
import EstadioCore

struct InAppWebPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TDTStore.self) private var tdtStore
    let initialChannel: TDTChannel
    let url: URL

    @State private var currentChannel: TDTChannel
    @State private var isLoading = true
    @State private var isolateVideo = false
    @State private var showHUD = true

    init(channel: TDTChannel, url: URL) {
        self.initialChannel = channel
        self.url = url
        _currentChannel = State(initialValue: channel)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebPlayerRepresentable(
                url: url,
                availableChannels: tdtStore.tvChannels,
                isolateVideo: $isolateVideo,
                isLoading: $isLoading,
                onChannelDetected: { detected in
                    currentChannel = detected
                }
            )
            .ignoresSafeArea()
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showHUD.toggle()
                }
            }

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.2)
                    Text("Conectando con \(currentChannel.name)…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.92))
            }

            if showHUD {
                VStack {
                    HStack(spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Cerrar canal")

                        ChannelLogoView(url: currentChannel.logoURL, name: currentChannel.name)
                            .frame(width: 36, height: 36)

                        HStack(spacing: 6) {
                            Text(currentChannel.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("EN VIVO")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .fixedSize()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EstadioTheme.liveRed, in: Capsule())
                        }

                        Spacer()

                        Button {
                            isolateVideo.toggle()
                        } label: {
                            Label(isolateVideo ? "Ver web" : "Modo cine", systemImage: isolateVideo ? "safari" : "play.rectangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .background(
                        LinearGradient(
                            colors: [.black.opacity(0.8), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    Spacer()
                }
            }
        }
        .statusBarHidden(!showHUD)
    }
}

private struct WebPlayerRepresentable: UIViewRepresentable {
    let url: URL
    let availableChannels: [TDTChannel]
    @Binding var isolateVideo: Bool
    @Binding var isLoading: Bool
    let onChannelDetected: (TDTChannel) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            availableChannels: availableChannels,
            isolateVideo: $isolateVideo,
            isLoading: $isLoading,
            onChannelDetected: onChannelDetected
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()
        config.userContentController.add(context.coordinator, name: "estadioVideoReady")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.allowsBackForwardNavigationGestures = false
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        context.coordinator.observeMetadata(on: webView)

        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.availableChannels = availableChannels
        if !isLoading {
            context.coordinator.applyVideoMode(on: webView, enabled: isolateVideo)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var availableChannels: [TDTChannel]
        @Binding var isolateVideo: Bool
        @Binding var isLoading: Bool
        let onChannelDetected: (TDTChannel) -> Void
        private var urlObservation: NSKeyValueObservation?
        private var titleObservation: NSKeyValueObservation?

        init(
            availableChannels: [TDTChannel],
            isolateVideo: Binding<Bool>,
            isLoading: Binding<Bool>,
            onChannelDetected: @escaping (TDTChannel) -> Void
        ) {
            self.availableChannels = availableChannels
            _isolateVideo = isolateVideo
            _isLoading = isLoading
            self.onChannelDetected = onChannelDetected
        }

        func observeMetadata(on webView: WKWebView) {
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] _, change in
                let newURL = change.newValue ?? nil
                Task { @MainActor [weak self] in
                    self?.detectChannel(url: newURL, title: webView.title)
                }
            }
            titleObservation = webView.observe(\.title, options: [.new]) { [weak self] _, change in
                let newTitle = change.newValue ?? nil
                Task { @MainActor [weak self] in
                    self?.detectChannel(url: webView.url, title: newTitle)
                }
            }
        }

        private func detectChannel(url: URL?, title: String?) {
            let urlLower = url?.absoluteString.lowercased() ?? ""
            let titleLower = title?.lowercased() ?? ""

            if let match = availableChannels.first(where: { ch in
                if let webHost = ch.webURL?.host?.lowercased(), urlLower.contains(webHost) {
                    return true
                }
                let nameKey = ch.name.lowercased()
                return !nameKey.isEmpty && (urlLower.contains(nameKey.replacingOccurrences(of: " ", with: "")) || titleLower.contains(nameKey))
            }) {
                onChannelDetected(match)
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "estadioVideoReady" {
                isolateVideo = true
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let targetURL = navigationAction.request.url,
                  let scheme = targetURL.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading = false
            startAutoSetup(on: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            isLoading = false
        }

        private func startAutoSetup(on webView: WKWebView) {
            let js = """
            (function() {
                var attempts = 0;
                var timer = setInterval(function() {
                    attempts++;
                    var consentBtn = document.querySelector('#didomi-notice-agree-button, button[id*="accept"], button[class*="accept"]');
                    if (consentBtn) { consentBtn.click(); }
                    var v = document.querySelector('video');
                    if (v) {
                        v.setAttribute('playsinline', '');
                        v.play().catch(function(){});
                        if (v.readyState >= 2 && v.videoWidth > 0) {
                            window.webkit.messageHandlers.estadioVideoReady.postMessage(true);
                            clearInterval(timer);
                        }
                    }
                    if (attempts > 30) { clearInterval(timer); }
                }, 500);
            })();
            """
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        func applyVideoMode(on webView: WKWebView, enabled: Bool) {
            let js: String
            if enabled {
                js = """
                (function() {
                    var v = document.querySelector('video');
                    if (!v || v.videoWidth === 0) { return; }
                    var styleId = 'estadio-tv-cinema';
                    if (!document.getElementById(styleId)) {
                        var s = document.createElement('style');
                        s.id = styleId;
                        s.textContent = 'html, body { background: #000 !important; overflow: hidden !important; } ' +
                          'video { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; object-fit: contain !important; background: #000 !important; z-index: 2147483647 !important; }';
                        document.head.appendChild(s);
                    }
                })();
                """
            } else {
                js = """
                (function() {
                    var s = document.getElementById('estadio-tv-cinema');
                    if (s) s.remove();
                })();
                """
            }
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
