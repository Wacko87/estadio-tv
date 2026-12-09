import SwiftUI
import EstadioCore

struct TDTView: View {
    @Environment(TDTStore.self) private var tdtStore
    @Environment(LibraryStore.self) private var libraryStore
    let onPlayTDT: (TDTChannel) -> Void

    @State private var mode: TDTMode = .tv
    @State private var selectedAmbit: String?
    @State private var searchText = ""

    private enum TDTMode: String, CaseIterable, Identifiable {
        case tv = "TV en Abierto"
        case radio = "Radios"
        var id: String { rawValue }
    }

    private var ambits: [String] {
        mode == .tv ? tdtStore.tvAmbits : tdtStore.radioAmbits
    }

    private var filteredChannels: [TDTChannel] {
        let base = mode == .tv ? tdtStore.tvChannels : tdtStore.radioChannels
        return base.filter { ch in
            let matchesAmbit = selectedAmbit == nil || ch.ambit == selectedAmbit
            let matchesSearch = searchText.isEmpty || ch.name.localizedCaseInsensitiveContains(searchText)
            return matchesAmbit && matchesSearch
        }
    }

    var body: some View {
        Group {
            if tdtStore.isLoading && tdtStore.tvChannels.isEmpty {
                ProgressView("Cargando canales TDT España…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    Picker("Tipo", selection: $mode) {
                        ForEach(TDTMode.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .onChange(of: mode) {
                        selectedAmbit = nil
                    }

                    ScrollView {
                        LazyVStack(spacing: 10, pinnedViews: [.sectionHeaders]) {
                            if let error = tdtStore.lastError {
                                Text(error)
                                    .font(.footnote)
                                    .foregroundStyle(.white)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(EstadioTheme.liveRed.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                            }

                            Section {
                                if filteredChannels.isEmpty {
                                    ContentUnavailableView(
                                        "Sin resultados",
                                        systemImage: mode == .tv ? "tv.slash" : "radio",
                                        description: Text("No hay canales que coincidan con el filtro actual.")
                                    )
                                    .padding(.top, 32)
                                } else {
                                    ForEach(filteredChannels) { channel in
                                        TDTChannelRow(
                                            channel: channel,
                                            program: libraryStore.isAntiSpoilerEnabled ? nil : tdtStore.currentProgram(for: channel),
                                            isAntiSpoiler: libraryStore.isAntiSpoilerEnabled,
                                            onPlay: { onPlayTDT(channel) }
                                        )
                                    }
                                }
                            } header: {
                                ambitStrip
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .refreshable {
                        await tdtStore.loadIfNeeded(forceRefresh: true)
                    }
                }
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("TDT España")
        .searchable(text: $searchText, prompt: mode == .tv ? "Buscar canal TDT" : "Buscar emisora")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await tdtStore.loadIfNeeded(forceRefresh: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(tdtStore.isLoading)
                .accessibilityLabel("Actualizar TDTChannels")
            }
        }
        .task {
            await tdtStore.loadIfNeeded()
        }
    }

    private var ambitStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TDTAmbitChip(title: "Todos", isSelected: selectedAmbit == nil) {
                    selectedAmbit = nil
                }
                ForEach(ambits, id: \.self) { ambit in
                    TDTAmbitChip(title: ambit, isSelected: selectedAmbit == ambit) {
                        selectedAmbit = ambit
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(EstadioTheme.background.opacity(0.95))
    }
}

private struct TDTAmbitChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? .white : EstadioTheme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? EstadioTheme.liveRed : EstadioTheme.surface, in: Capsule())
                .overlay(Capsule().stroke(isSelected ? Color.clear : EstadioTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct TDTChannelRow: View {
    let channel: TDTChannel
    let program: EPGProgram?
    let isAntiSpoiler: Bool
    let onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                ChannelLogoView(url: channel.logoURL, name: channel.name)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(channel.name)
                            .font(.headline)
                            .foregroundStyle(EstadioTheme.textPrimary)
                            .lineLimit(1)

                        Text(channel.isRadio ? "RADIO" : (channel.isWebOnly ? "WEB" : "TDT"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(channel.isRadio ? EstadioTheme.gold : (channel.isWebOnly ? EstadioTheme.textSecondary.opacity(0.6) : EstadioTheme.liveRed), in: Capsule())
                    }

                    if isAntiSpoiler {
                        Text("Modo Anti-Spoiler activo")
                            .font(.subheadline)
                            .foregroundStyle(EstadioTheme.textSecondary)
                            .lineLimit(1)
                    } else if let program {
                        Text(program.title)
                            .font(.subheadline)
                            .foregroundStyle(EstadioTheme.textSecondary)
                            .lineLimit(1)
                        ProgressView(value: program.progress())
                            .tint(EstadioTheme.liveRed)
                            .scaleEffect(y: 0.75, anchor: .center)
                    } else {
                        Text(channel.ambit)
                            .font(.subheadline)
                            .foregroundStyle(EstadioTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundStyle(EstadioTheme.liveRed)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(EstadioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(EstadioTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
