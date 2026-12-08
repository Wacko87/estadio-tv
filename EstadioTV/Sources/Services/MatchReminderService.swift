import Foundation
import UserNotifications
import Observation
import EstadioCore

@MainActor
@Observable
final class MatchReminderService {
    private(set) var scheduledIDs: Set<String> = []

    init() {
        Task { await refreshPending() }
    }

    func reminderKey(channelID: Int, programID: String) -> String {
        "estadio-reminder-\(channelID)-\(programID)"
    }

    func isScheduled(channelID: Int, programID: String) -> Bool {
        scheduledIDs.contains(reminderKey(channelID: channelID, programID: programID))
    }

    func toggleReminder(channel: LiveChannel, program: EPGProgram) async {
        let key = reminderKey(channelID: channel.streamID, programID: program.id)
        let center = UNUserNotificationCenter.current()

        if scheduledIDs.contains(key) {
            center.removePendingNotificationRequests(withIdentifiers: [key])
            scheduledIDs.remove(key)
            return
        }

        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let targetDate = program.start.addingTimeInterval(-5 * 60)
        let fireDate = targetDate > .now ? targetDate : Date.now.addingTimeInterval(10)
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)

        let content = UNMutableNotificationContent()
        content.title = "Empieza en breve: \(program.title)"
        content.body = "Pulsa para abrir \(channel.name) en directo en Estadio TV."
        content.sound = .default
        content.userInfo = ["streamID": channel.streamID]

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: key, content: content, trigger: trigger)

        try? await center.add(request)
        scheduledIDs.insert(key)
    }

    func refreshPending() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        scheduledIDs = Set(requests.map(\.identifier))
    }
}
