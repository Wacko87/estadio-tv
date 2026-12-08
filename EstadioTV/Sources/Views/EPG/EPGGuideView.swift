import SwiftUI
import EstadioCore

struct EPGGuideView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(MatchReminderService.self) private var reminderService
    let onPlayChannel: (LiveChannel) -> Void
    let onPlayCatchup: (LiveChannel, EPGProgram) -> Void

    @State private var searchText = ""

    private var guideChannels: [LiveChannel] {
        let base = store.favoriteChannels.isEmpty ? store.visibleChannels : store.favoriteChannels
        guard !searchText.isEmpty else { return Array(base.prefix(60)) }
        return store.visibleChannels.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        Group {
            if store.visibleChannels.isEmpty {
                ContentUnavailableView(
                    "Sin programación",
                    systemImage: "calendar.day.timeline.left",
                    description: Text("Conecta y actualiza un servidor para ver la guía EPG de tus canales.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(guideChannels) { channel in
                            EPGChannelRow(
                                channel: channel,
                                programs: store.epgByStreamID[channel.streamID] ?? [],
                                isReminderScheduled: { program in
                                    reminderService.isScheduled(channelID: channel.streamID, programID: program.id)
                                },
                                onToggleReminder: { program in
                                    Task { await reminderService.toggleReminder(channel: channel, program: program) }
                                },
                                onPlay: { onPlayChannel(channel) },
                                onPlayCatchup: { program in onPlayCatchup(channel, program) }
                            )
                            .task {
                                if store.epgByStreamID[channel.streamID] == nil {
                                    await store.loadShortEPG(for: channel.streamID)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("Guía EPG")
        .searchable(text: $searchText, prompt: "Filtrar canal en guía")
    }
}

private struct EPGChannelRow: View {
    let channel: LiveChannel
    let programs: [EPGProgram]
    let isReminderScheduled: (EPGProgram) -> Bool
    let onToggleReminder: (EPGProgram) -> Void
    let onPlay: () -> Void
    let onPlayCatchup: (EPGProgram) -> Void

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onPlay) {
                HStack(spacing: 10) {
                    ChannelLogoView(urlString: channel.iconURL, name: channel.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(channel.name)
                            .font(.headline)
                            .foregroundStyle(EstadioTheme.textPrimary)
                        Text("Pulsa para ver en directo")
                            .font(.caption)
                            .foregroundStyle(EstadioTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(EstadioTheme.liveRed)
                }
            }
            .buttonStyle(.plain)

            if programs.isEmpty {
                Text("Sin información de programación disponible")
                    .font(.caption)
                    .foregroundStyle(EstadioTheme.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(programs.prefix(4)) { program in
                            let isLive = program.isLive()
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text("\(Self.timeFormatter.string(from: program.start)) - \(Self.timeFormatter.string(from: program.end))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(isLive ? EstadioTheme.liveRed : EstadioTheme.textSecondary)
                                    if isLive {
                                        Text("AHORA")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(EstadioTheme.liveRed)
                                    }
                                }
                                Text(program.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(EstadioTheme.textPrimary)
                                    .lineLimit(2)

                                if isLive {
                                    ProgressView(value: program.progress())
                                        .tint(EstadioTheme.liveRed)
                                }

                                if channel.hasArchive && program.start <= .now {
                                    Button {
                                        onPlayCatchup(program)
                                    } label: {
                                        Label("Ver desde inicio", systemImage: "clock.arrow.circlepath")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(EstadioTheme.gold)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 2)
                                } else if program.start > .now {
                                    let scheduled = isReminderScheduled(program)
                                    Button {
                                        onToggleReminder(program)
                                    } label: {
                                        Label(
                                            scheduled ? "Aviso activado" : "Avisarme 5 min antes",
                                            systemImage: scheduled ? "bell.fill" : "bell"
                                        )
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(scheduled ? EstadioTheme.gold : EstadioTheme.textSecondary)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 2)
                                }
                            }
                            .frame(width: 210, alignment: .leading)
                            .padding(10)
                            .background(
                                isLive ? EstadioTheme.surfaceElevated : EstadioTheme.background,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(isLive ? EstadioTheme.liveRed.opacity(0.6) : EstadioTheme.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(EstadioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(EstadioTheme.border, lineWidth: 1)
        )
    }
}
