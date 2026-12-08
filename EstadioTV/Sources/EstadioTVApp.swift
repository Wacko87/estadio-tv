import SwiftUI
import EstadioCore

@main
struct EstadioTVApp: App {
    @State private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
