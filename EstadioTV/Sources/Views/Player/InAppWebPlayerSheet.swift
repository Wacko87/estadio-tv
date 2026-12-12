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
    @State private var engine = WebPlayerEngine()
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
            WebPlayerRepresentable(webView: engine.webView)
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

            if !isMinimized && engine.isLoading {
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
                            engine.toggleCinemaMode()
                        } label: {
                            Label(engine.isolateVideo ? "Ver web" : "Modo cine", systemImage: engine.isolateVideo ? "safari" : "play.rectangle.fill")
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
        .task {
            engine.onDetectedChannelChange = { detectedURL, detectedTitle in
                syncChannelIfNeeded(urlString: detectedURL, title: detectedTitle)
            }
            engine.load(url: currentURL)
        }
        .onChange(of: url) { _, newURL in
            if currentURL != newURL {
                currentChannel = initialChannel
                currentURL = newURL
                engine.load(url: newURL)
            }
        }
        .onDisappear {
            engine.tearDown()
        }
    }

    private func stepWebChannel(offset: Int) {
        guard !webChannels.isEmpty,
              let idx = webChannels.firstIndex(where: { $0.id == currentChannel.id }) else {
            return
        }
        let next = webChannels[(idx + offset + webChannels.count) % webChannels.count]
        guard let nextURL = next.webURL else { return }
        currentChannel = next
        currentURL = nextURL
        engine.load(url: nextURL)
    }

    private func syncChannelIfNeeded(urlString: String, title: String) {
        if let matched = WebPlayerScripts.matchChannel(
            urlString: urlString,
            title: title,
            in: webChannels
        ), matched.id != currentChannel.id {
            currentChannel = matched
            if let matchedURL = matched.webURL {
                currentURL = matchedURL
            }
        }
    }
}

private struct WebPlayerRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
