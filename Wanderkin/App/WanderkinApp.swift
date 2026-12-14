import SwiftUI

@main
struct WanderkinApp: App {
    @State private var store = GameStore()

    init() {
        Backend.start()
        // Style UIKit's navigation bars before the first screen is built, so titles use the game's fonts.
        ThemeChrome.apply(Theme.at(Date()))
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(store)
                .task { await store.refreshLiveConfig() }
                .onOpenURL { store.handle(url: $0) }
        }
        // Background wakes (BGAppRefreshTask): steps, hatches, widgets, reminders. See Retention.swift.
        .backgroundTask(.appRefresh(GameStore.refreshTaskID)) { [store] in
            await store.backgroundRefresh()
        }
    }
}
