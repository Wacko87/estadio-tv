import Foundation
import Observation
import WebKit
import EstadioCore

enum WebPlayerScripts {
    static let adBlockIdentifier = "EstadioAdBlock"

    static let adBlockRulesJSON = """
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

    static let autoSetupJS = """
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

    static func cinemaModeJS(enabled: Bool) -> String {
        if enabled {
            return """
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
        }

        return """
        (function() {
            var s = document.getElementById('estadio-tv-cinema');
            if (s) s.remove();
            document.querySelectorAll('.estadio-video-ancestor').forEach(function(el) {
                el.classList.remove('estadio-video-ancestor');
            });
        })();
        """
    }

    static func matchChannel(urlString: String, title: String, in channels: [TDTChannel]) -> TDTChannel? {
        let normalizedURL = urlString.lowercased()
        let normalizedTitle = title.lowercased()
        return channels.first { channel in
            guard let webURL = channel.webURL?.absoluteString.lowercased() else { return false }
            if normalizedURL == webURL || normalizedURL.contains(webURL) {
                return true
            }
            let slug = channel.name.lowercased()
                .folding(options: .diacriticInsensitive, locale: .current)
                .replacingOccurrences(of: " ", with: "")
            return !slug.isEmpty && (normalizedURL.contains(slug) || normalizedTitle.contains(slug))
        }
    }
}

@MainActor
@Observable
final class WebPlayerEngine: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    private(set) var isLoading = true
    private(set) var isolateVideo = true

    let webView: WKWebView
    private var loadedURL: URL?
    private var hasInstalledContentBlocker = false
    var onDetectedChannelChange: ((String, String) -> Void)?

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.isOpaque = false
        wv.backgroundColor = .black
        wv.scrollView.backgroundColor = .black
        wv.allowsBackForwardNavigationGestures = false
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        self.webView = wv

        super.init()

        config.userContentController.add(self, name: "estadioVideoReady")
        config.userContentController.add(self, name: "estadioChannelChanged")
        wv.navigationDelegate = self
    }

    func load(url: URL) {
        guard loadedURL != url else { return }
        loadedURL = url
        isLoading = true

        if hasInstalledContentBlocker {
            webView.load(URLRequest(url: url))
            return
        }

        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: WebPlayerScripts.adBlockIdentifier,
            encodedContentRuleList: WebPlayerScripts.adBlockRulesJSON
        ) { [weak self] ruleList, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hasInstalledContentBlocker = true
                if let ruleList {
                    self.webView.configuration.userContentController.add(ruleList)
                }
                self.webView.load(URLRequest(url: url))
            }
        }
    }

    func toggleCinemaMode() {
        isolateVideo.toggle()
        applyVideoMode()
    }

    func applyVideoMode() {
        guard !isLoading else { return }
        webView.evaluateJavaScript(WebPlayerScripts.cinemaModeJS(enabled: isolateVideo), completionHandler: nil)
    }

    func tearDown() {
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "estadioVideoReady")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "estadioChannelChanged")
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "estadioVideoReady" {
            isolateVideo = true
            webView.evaluateJavaScript(WebPlayerScripts.cinemaModeJS(enabled: true), completionHandler: nil)
        } else if message.name == "estadioChannelChanged",
                  let body = message.body as? [String: String] {
            let detectedURL = body["url"] ?? ""
            let detectedTitle = body["title"] ?? ""
            if !detectedURL.isEmpty {
                loadedURL = URL(string: detectedURL) ?? loadedURL
            }
            onDetectedChannelChange?(detectedURL, detectedTitle)
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard let targetURL = navigationAction.request.url,
              let scheme = targetURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return .cancel
        }
        if navigationAction.navigationType == .linkActivated {
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        webView.evaluateJavaScript(WebPlayerScripts.autoSetupJS, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }
}
