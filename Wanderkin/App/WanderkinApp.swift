import SwiftUI

@main
struct WanderkinApp: App {
    @State private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            RootView().environment(store)
        }
    }
}
