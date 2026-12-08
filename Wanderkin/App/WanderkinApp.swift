import SwiftUI

@main
struct WanderkinApp: App {
    @State private var store = GameStore()

    init() { Backend.start() }

    var body: some Scene {
        WindowGroup {
            RootView().environment(store)
                .task { await store.refreshLiveConfig() }
                .onOpenURL { store.handle(url: $0) }
        }
    }
}
