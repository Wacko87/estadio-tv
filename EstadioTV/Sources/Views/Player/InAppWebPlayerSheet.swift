import SwiftUI
import WebKit
import EstadioCore

struct InAppWebPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let channel: TDTChannel
    let url: URL

    @State private var isLoading = true
    @State private var isolateVideo = true
    @State private var showHUD = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebPlayerRepresentable(
                url: url,
                isolateVideo: isolateVideo,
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
                    Text("Conectando con \(channel.name)…")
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

                        ChannelLogoView(url: channel.logoURL, name: channel.name)
                            .frame(width: 36, height: 36)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(channel.name)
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
    let isolateVideo: Bool
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.allowsBackForwardNavigationGestures = false
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.isolateVideo = isolateVideo
        if !isLoading {
            context.coordinator.applyVideoMode(on: webView)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var isLoading: Bool
        var isolateVideo = true

        init(isLoading: Binding<Bool>) {
            _isLoading = isLoading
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
            applyVideoMode(on: webView)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.8))
                isLoading = false
                applyVideoMode(on: webView)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            isLoading = false
        }

        func applyVideoMode(on webView: WKWebView) {
            let js: String
            if isolateVideo {
                js = """
                (function() {
                    var styleId = 'estadio-tv-cinema';
                    var existing = document.getElementById(styleId);
                    if (!existing) {
                        var s = document.createElement('style');
                        s.id = styleId;
                        s.textContent = 'html, body { background: #000 !important; overflow: hidden !important; } ' +
                          'header, footer, nav, [class*="cookie"], [id*="cookie"], [class*="banner"], [class*="consent"], #didomi-host { display: none !important; } ' +
                          'video { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; object-fit: contain !important; background: #000 !important; z-index: 2147483647 !important; }';
                        document.head.appendChild(s);
                    }
                    var v = document.querySelector('video');
                    if (v) {
                        v.setAttribute('playsinline', '');
                        v.play().catch(function(){});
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
