import SwiftUI
import WebKit
import EstadioCore

struct InAppWebPlayerSheet: View {
    @Environment(TDTStore.self) private var tdtStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let initialChannel: TDTChannel
    let url: URL
    @Binding var isMinimized: Bool
    let onClose: () -> Void

    @State private var currentChannel: TDTChannel
    @State private var currentURL: URL
    @State private var isLoading = true
    @State private var isolateVideo = true
    @State private var showHUD = true

    init(
        channel: TDTChannel,
        url: URL,
        isMinimized: Binding<Bool>,
        onClose: @escaping () -> Void
    ) {
        self.initialChannel = channel
        self.url = url
        _isMinimized = isMinimized
        self.onClose = onClose
        _currentChannel = State(initialValue: channel)
        _currentURL = State(initialValue: url)
    }

    private var webChannels: [TDTChannel] {
        tdtStore.tvChannels.filter { $0.isWebOnly }
    }

    var body: some View {
        let miniBottomPadding: CGFloat = horizontalSizeClass == .regular ? 18 : 58

        ZStack(alignment: isMinimized ? .bottomLeading : .center) {
            if !isMinimized {
                Color.black.ignoresSafeArea()
            }

            if isMinimized {
                HStack(spacing: 12) {
                    Color.clear
                        .frame(width: 112, height: 64)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(currentChannel.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(EstadioTheme.liveRed)
                                .frame(width: 6, height: 6)
                            Text("WEB • EN VIVO")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                            isMinimized = false
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel("Expandir canal")

                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel("Cerrar canal")
                }
                .padding(8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        isMinimized = false
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 360 : .infinity)
                .padding(.horizontal, 12)
                .padding(.bottom, miniBottomPadding)
            }

            // Única instancia persistente de WebPlayerRepresentable para no recargar el directo ni los anuncios al minimizar.
            WebPlayerRepresentable(
                url: currentURL,
                isolateVideo: $isolateVideo,
                isLoading: $isLoading,
                onDetectedChannelChange: { detectedURL, detectedTitle in
                    syncChannelIfNeeded(urlString: detectedURL, title: detectedTitle)
                }
            )
            .frame(
                width: isMinimized ? 112 : nil,
                height: isMinimized ? 64 : nil
            )
            .frame(
                maxWidth: isMinimized ? nil : .infinity,
                maxHeight: isMinimized ? nil : .infinity
            )
            .clipShape(RoundedRectangle(cornerRadius: isMinimized ? 10 : 0))
            .padding(.leading, isMinimized ? 20 : 0)
            .padding(.bottom, isMinimized ? miniBottomPadding + 8 : 0)
            .allowsHitTesting(!isMinimized)
            .onTapGesture {
                if !isMinimized {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showHUD.toggle()
                    }
                }
            }

            if !isMinimized && isLoading {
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

            if !isMinimized && showHUD {
                VStack {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                                isMinimized = true
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Minimizar canal")

                        Button {
                            onClose()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Cerrar canal")

                        ChannelLogoView(url: currentChannel.logoURL, name: currentChannel.name)
                            .frame(width: 34, height: 34)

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
        .statusBarHidden(!isMinimized && !showHUD)
        .onChange(of: url) { _, newURL in
            if currentURL != newURL {
                isLoading = true
                currentChannel = initialChannel
                currentURL = newURL
            }
        }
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

    private func syncChannelIfNeeded(urlString: String, title: String) {
        let normalizedURL = urlString.lowercased()
        let normalizedTitle = title.lowercased()
        if let matched = webChannels.first(where: { channel in
            guard let webURL = channel.webURL?.absoluteString.lowercased() else { return false }
            if normalizedURL == webURL || normalizedURL.contains(webURL) {
                return true
            }
            let slug = channel.name.lowercased()
                .folding(options: .diacriticInsensitive, locale: .current)
                .replacingOccurrences(of: " ", with: "")
            return !slug.isEmpty && (normalizedURL.contains(slug) || normalizedTitle.contains(slug))
        }), matched.id != currentChannel.id {
            currentChannel = matched
            if let matchedURL = matched.webURL {
                currentURL = matchedURL
            }
        }
    }
}

private struct WebPlayerRepresentable: UIViewRepresentable {
    let url: URL
    @Binding var isolateVideo: Bool
    @Binding var isLoading: Bool
    var onDetectedChannelChange: (String, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            url: url,
            isolateVideo: $isolateVideo,
            isLoading: $isLoading,
            onDetectedChannelChange: onDetectedChannelChange
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()
        config.userContentController.add(context.coordinator, name: "estadioVideoReady")
        config.userContentController.add(context.coordinator, name: "estadioChannelChanged")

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
        var onDetectedChannelChange: (String, String) -> Void

        init(
            url: URL,
            isolateVideo: Binding<Bool>,
            isLoading: Binding<Bool>,
            onDetectedChannelChange: @escaping (String, String) -> Void
        ) {
            self.loadedURL = url
            _isolateVideo = isolateVideo
            _isLoading = isLoading
            self.onDetectedChannelChange = onDetectedChannelChange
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
                if let webView = message.webView {
                    applyVideoMode(on: webView, enabled: true)
                }
            } else if message.name == "estadioChannelChanged",
                      let body = message.body as? [String: String] {
                let detectedURL = body["url"] ?? ""
                let detectedTitle = body["title"] ?? ""
                if !detectedURL.isEmpty {
                    loadedURL = URL(string: detectedURL) ?? loadedURL
                }
                onDetectedChannelChange(detectedURL, detectedTitle)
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
                    hs.textContent = 'aside, header, footer, nav, [class*="sidebar"], [class*="directos"], [class*="channel-list"], [class*="channels"], [class*="Channel"], [class*="rail"], [class*="related"], [data-testid*="channel"] { display: none !important; pointer-events: none !important; }';
                    document.head.appendChild(hs);
                }
                var lastHref = location.href;
                var lastTitle = document.title;
                var attempts = 0;
                var timer = setInterval(function() {
                    attempts++;
                    if (location.href !== lastHref || document.title !== lastTitle) {
                        lastHref = location.href;
                        lastTitle = document.title;
                        try {
                            window.webkit.messageHandlers.estadioChannelChanged.postMessage({ url: lastHref, title: lastTitle });
                        } catch(e) {}
                    }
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
                    document.querySelectorAll('.estadio-video-ancestor').forEach(function(el) {
                        el.classList.remove('estadio-video-ancestor');
                    });
                    var p = v.parentElement;
                    while (p && p !== document.documentElement) {
                        p.classList.add('estadio-video-ancestor');
                        p = p.parentElement;
                    }
                    var styleId = 'estadio-tv-cinema';
                    if (!document.getElementById(styleId)) {
                        var s = document.createElement('style');
                        s.id = styleId;
                        s.textContent = 'html, body { background: #000 !important; overflow: hidden !important; width: 100vw !important; height: 100vh !important; margin: 0 !important; padding: 0 !important; } ' +
                          'body *:not(video):not(.estadio-video-ancestor) { display: none !important; pointer-events: none !important; visibility: hidden !important; } ' +
                          '.estadio-video-ancestor { position: static !important; transform: none !important; z-index: auto !important; overflow: visible !important; width: 100vw !important; height: 100vh !important; max-width: none !important; max-height: none !important; margin: 0 !important; padding: 0 !important; background: #000 !important; } ' +
                          'video { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; object-fit: contain !important; background: #000 !important; z-index: 2147483647 !important; display: block !important; visibility: visible !important; }';
                        document.head.appendChild(s);
                    }
                })();
                """
            } else {
                js = """
                (function() {
                    var s = document.getElementById('estadio-tv-cinema');
                    if (s) s.remove();
                    document.querySelectorAll('.estadio-video-ancestor').forEach(function(el) {
                        el.classList.remove('estadio-video-ancestor');
                    });
                })();
                """
            }
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
