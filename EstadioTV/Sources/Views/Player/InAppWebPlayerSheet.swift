import SwiftUI
import WebKit
import EstadioCore

struct InAppWebPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TDTStore.self) private var tdtStore
    let initialChannel: TDTChannel
    let url: URL

    @State private var currentChannel: TDTChannel
    @State private var currentURL: URL
    @State private var isLoading = true
    @State private var isolateVideo = true
    @State private var showHUD = true

    init(channel: TDTChannel, url: URL) {
        self.initialChannel = channel
        self.url = url
        _currentChannel = State(initialValue: channel)
        _currentURL = State(initialValue: url)
    }

    private var webChannels: [TDTChannel] {
        tdtStore.tvChannels.filter { $0.isWebOnly }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebPlayerRepresentable(
                url: currentURL,
                isolateVideo: $isolateVideo,
                isLoading: $isLoading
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
                    HStack(spacing: 10) {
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
                                .fixedSize()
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

                    if webChannels.count > 1 {
                        HStack(spacing: 12) {
                            Button {
                                stepWebChannel(offset: -1)
                            } label: {
                                Label("Anterior", systemImage: "chevron.left")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .fixedSize()
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }

                            RoundedRectangle(cornerRadius: 2)
                                .fill(EstadioTheme.liveRed)
                                .frame(maxWidth: .infinity, maxHeight: 3)

                            Button {
                                stepWebChannel(offset: 1)
                            } label: {
                                Label("Siguiente", systemImage: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .fixedSize()
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.8)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                }
            }
        }
        .statusBarHidden(!showHUD)
    }

    private func stepWebChannel(offset: Int) {
        guard !webChannels.isEmpty,
              let idx = webChannels.firstIndex(where: { $0.id == currentChannel.id }) else {
            return
        }
        let next = webChannels[(idx + offset + webChannels.count) % webChannels.count]
        guard let nextURL = next.webURL else { return }
        isLoading = true
        currentChannel = next
        currentURL = nextURL
    }
}

private struct WebPlayerRepresentable: UIViewRepresentable {
    let url: URL
    @Binding var isolateVideo: Bool
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url, isolateVideo: $isolateVideo, isLoading: $isLoading)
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

        context.coordinator.installContentBlockerAndLoad(url: url, on: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.loadedURL != url {
            context.coordinator.loadedURL = url
            webView.load(URLRequest(url: url))
            return
        }
        if !isLoading {
            context.coordinator.applyVideoMode(on: webView, enabled: isolateVideo)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var loadedURL: URL
        @Binding var isolateVideo: Bool
        @Binding var isLoading: Bool

        init(url: URL, isolateVideo: Binding<Bool>, isLoading: Binding<Bool>) {
            self.loadedURL = url
            _isolateVideo = isolateVideo
            _isLoading = isLoading
        }

        func installContentBlockerAndLoad(url: URL, on webView: WKWebView) {
            let rulesJSON = """
            [
              {"trigger":{"url-filter":".*doubleclick\\\\.net.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*googlesyndication\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*googleadservices\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*imasdk\\\\.googleapis\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*taboola\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*outbrain\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*criteo\\\\.(com|net).*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*pubmatic\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*smartadserver\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*adnxs\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*teads\\\\.tv.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*rubiconproject\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*scorecardresearch\\\\.com.*"},"action":{"type":"block"}},
              {"trigger":{"url-filter":".*moatads\\\\.com.*"},"action":{"type":"block"}}
            ]
            """
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "EstadioAdBlock",
                encodedContentRuleList: rulesJSON
            ) { ruleList, _ in
                Task { @MainActor in
                    if let ruleList {
                        webView.configuration.userContentController.add(ruleList)
                    }
                    webView.load(URLRequest(url: url))
                }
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
            // Bloquea que el usuario navegue por enlaces de la web a otros canales/artículos.
            if navigationAction.navigationType == .linkActivated {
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
                var hideAsideId = 'estadio-hide-sidebars';
                if (!document.getElementById(hideAsideId)) {
                    var hs = document.createElement('style');
                    hs.id = hideAsideId;
                    hs.textContent = 'aside, header, footer, nav, [class*="sidebar"], [class*="directos"], [class*="channel-list"], [class*="channels"], [class*="rail"], [class*="related"] { display: none !important; pointer-events: none !important; }';
                    document.head.appendChild(hs);
                }
                var attempts = 0;
                var timer = setInterval(function() {
                    attempts++;
                    var consentBtn = document.querySelector('#didomi-notice-agree-button, button[id*="accept"], button[class*="accept"]');
                    if (consentBtn) { consentBtn.click(); }
                    var skipBtn = document.querySelector('[class*="skip"], [id*="skip"], button[aria-label*="Saltar"], button[aria-label*="Skip"]');
                    if (skipBtn) { skipBtn.click(); }
                    var v = document.querySelector('video');
                    if (v) {
                        v.setAttribute('playsinline', '');
                        var isAdPlaying = isFinite(v.duration) && v.duration > 0 && v.duration < 90;
                        v.muted = isAdPlaying;
                        if (isAdPlaying && v.playbackRate < 2.0) {
                            try { v.playbackRate = 2.0; } catch(e) {}
                        } else if (!isAdPlaying && v.playbackRate !== 1.0) {
                            try { v.playbackRate = 1.0; } catch(e) {}
                        }
                        v.play().catch(function(){});
                        if (v.readyState >= 2 && v.videoWidth > 0 && !isAdPlaying) {
                            window.webkit.messageHandlers.estadioVideoReady.postMessage(true);
                        }
                    }
                    if (attempts > 120) { clearInterval(timer); }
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
                          'aside, header, footer, nav, [class*="sidebar"], [class*="directos"], [class*="channel-list"], [class*="channels"] { display: none !important; } ' +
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
