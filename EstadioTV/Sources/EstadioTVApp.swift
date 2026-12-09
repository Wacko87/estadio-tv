import SwiftUI
import UserNotifications
import EstadioCore

final class EstadioAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let streamID = response.notification.request.content.userInfo["streamID"] as? Int
        if let streamID, let url = URL(string: "estadiotv://channel/\(streamID)") {
            Task { @MainActor in
                await UIApplication.shared.open(url)
            }
        }
        completionHandler()
    }
}

@main
struct EstadioTVApp: App {
    @UIApplicationDelegateAdaptor(EstadioAppDelegate.self) private var appDelegate
    @State private var store = LibraryStore()
    @State private var tdtStore = TDTStore()
    @State private var reminderService = MatchReminderService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(tdtStore)
                .environment(reminderService)
                .preferredColorScheme(.dark)
        }
    }
}
