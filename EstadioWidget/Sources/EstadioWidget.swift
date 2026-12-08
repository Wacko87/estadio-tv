import WidgetKit
import SwiftUI
import ActivityKit
import EstadioCore

struct EstadioWidgetEntry: TimelineEntry {
    let date: Date
    let channels: [WidgetChannelSnapshot]
}

struct EstadioWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> EstadioWidgetEntry {
        EstadioWidgetEntry(
            date: .now,
            channels: [
                WidgetChannelSnapshot(streamID: 1, name: "Estadio Deportes 1", programTitle: "Partido en directo", programEnd: nil),
                WidgetChannelSnapshot(streamID: 2, name: "Motor HD", programTitle: "Clasificación en vivo", programEnd: nil)
            ]
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (EstadioWidgetEntry) -> Void) {
        let items = WidgetSnapshotStore.load()
        completion(EstadioWidgetEntry(date: .now, channels: items))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EstadioWidgetEntry>) -> Void) {
        let items = WidgetSnapshotStore.load()
        let entry = EstadioWidgetEntry(date: .now, channels: items)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct EstadioWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EstadioWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(red: 0.863, green: 0.149, blue: 0.149))
                    .frame(width: 8, height: 8)
                Text("EN DIRECTO")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "sportscourt.fill")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }

            if entry.channels.isEmpty {
                Spacer()
                Text("Añade canales a favoritos en Estadio TV")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
            } else if family == .systemSmall, let first = entry.channels.first {
                Spacer()
                Text(first.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(first.programTitle ?? "Emisión en vivo")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
            } else {
                ForEach(entry.channels.prefix(3)) { item in
                    if let url = URL(string: "estadiotv://channel/\(item.streamID)") {
                        Link(destination: url) {
                            HStack(spacing: 8) {
                                Text(item.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.programTitle ?? "En directo")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.7))
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .widgetURL(entry.channels.first.flatMap { URL(string: "estadiotv://channel/\($0.streamID)") })
        .containerBackground(Color(red: 0.035, green: 0.043, blue: 0.059), for: .widget)
    }
}

struct EstadioLiveWidget: Widget {
    let kind = "EstadioLiveWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EstadioWidgetProvider()) { entry in
            EstadioWidgetView(entry: entry)
        }
        .configurationDisplayName("Favoritos En Directo")
        .description("Acceso rápido a tus canales deportivos favoritos.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct EstadioLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: EstadioActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Circle()
                    .fill(Color(red: 0.863, green: 0.149, blue: 0.149))
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.channelName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(context.state.programTitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer()
                if let end = context.state.endDate, end > .now {
                    Text(timerInterval: Date.now...end, countsDown: true)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
            }
            .padding(14)
            .widgetURL(URL(string: "estadiotv://channel/\(context.attributes.streamID)"))
            .activityBackgroundTint(Color(red: 0.035, green: 0.043, blue: 0.059))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.channelName, systemImage: "sportscourt.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("EN VIVO")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color(red: 0.863, green: 0.149, blue: 0.149))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.programTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            } compactLeading: {
                Circle()
                    .fill(Color(red: 0.863, green: 0.149, blue: 0.149))
                    .frame(width: 8, height: 8)
            } compactTrailing: {
                Text(context.attributes.channelName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            } minimal: {
                Image(systemName: "sportscourt.fill")
                    .foregroundStyle(Color(red: 0.863, green: 0.149, blue: 0.149))
            }
            .widgetURL(URL(string: "estadiotv://channel/\(context.attributes.streamID)"))
        }
    }
}

@main
struct EstadioWidgetBundle: WidgetBundle {
    var body: some Widget {
        EstadioLiveWidget()
        EstadioLiveActivityWidget()
    }
}
