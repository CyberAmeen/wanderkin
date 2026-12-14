import SwiftUI

/// Decides which screen to show, and pops up celebrations (hatches, growing up, gift eggs).
struct RootView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    /// Storybook by day, Night Atlas at night: re-checked every minute.
    @State private var theme = Theme.at(Date())
    @State private var tab: AppTab = DemoMode.tab.flatMap(AppTab.init(rawValue:)) ?? .home
    @State private var demoScreen = DemoMode.screen
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if store.state.hasPickedStarter {
                GeometryReader { geo in
                    // Wide space (iPhone Duo inner display): the bar becomes a rail on the leading edge,
                    // away from the status-bar area on the right. Otherwise a floating pill at the bottom.
                    if sizeClass == .regular || geo.size.width > 700 {
                        HStack(spacing: 0) {
                            WKTabBar(selection: $tab, vertical: true, badges: badges)
                                .padding(.leading, 12).padding(.vertical, 12)
                            tabs
                        }
                    } else {
                        tabs.safeAreaInset(edge: .bottom, spacing: 0) {
                            WKTabBar(selection: $tab, badges: badges)
                                .padding(.horizontal, 16).padding(.bottom, 4)
                        }
                    }
                }
                .background(theme.page.ignoresSafeArea())
                .id(theme.skin) // rebuild navigation bars so UIKit picks up the new look
            } else {
                NestView()
            }
        }
        .environment(\.theme, theme)
        .tint(theme.accent)
        .font(.nunito(.body))
        .preferredColorScheme(theme.isAtlas ? .dark : .light)
        .onAppear { ThemeChrome.apply(theme) }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                let now = Theme.at(Date())
                if now != theme { ThemeChrome.apply(now); theme = now }
            }
        }
        .fullScreenCover(item: hatchBinding) { kin in
            // Mythic and Starlit hatches always use the Night Atlas look.
            let grand = kin.morph == .starlit || CreatureLibrary.catalog.info(kin.species)?.rarity == .mythic
            HatchView(kin: kin) { store.dismissEvent() }
                .environment(\.theme, grand ? .atlas : theme)
        }
        .overlay(alignment: .top) { banner }
        // Screenshot mode can open one screen on top.
        .fullScreenCover(isPresented: Binding(get: { demoScreen == "kinweb" }, set: { if !$0 { demoScreen = nil } })) {
            KinWebView().environment(\.theme, theme)
        }
        .sheet(isPresented: Binding(get: { demoScreen == "card" }, set: { if !$0 { demoScreen = nil } })) {
            if let id = demoKin?.id { CardView(kinID: id).environment(\.theme, theme) }
        }
        .fullScreenCover(isPresented: Binding(get: { demoScreen == "hatch" }, set: { if !$0 { demoScreen = nil } })) {
            if let kin = demoKin { HatchView(kin: kin) { demoScreen = nil }.environment(\.theme, theme) }
        }
        .task {
            // Count steps now and every 20 seconds while the app is open.
            while !Task.isCancelled {
                await store.refresh()
                try? await Task.sleep(for: .seconds(20))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refresh(); await Reminders.shared.reschedule(store: store) } }
            if phase == .background {
                // Let iOS wake the game later to count steps, hatch eggs, update widgets and send reminders.
                GameStore.scheduleBackgroundRefresh()
                store.updateWidgets()
                Task { await Reminders.shared.reschedule(store: store) }
            }
        }
    }

    /// Screenshot mode: the Wanderkin the demo card / hatch screen shows (the buddy unless -WKKin picks another).
    private var demoKin: Wanderkin? {
        if let i = DemoMode.kinIndex, store.state.kin.indices.contains(i) { return store.state.kin[i] }
        return store.state.buddy
    }

    /// The four tabs, with the system tab bar hidden (WKTabBar replaces it).
    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView().tag(AppTab.home).toolbar(.hidden, for: .tabBar)
            ExpeditionsView().tag(AppTab.trips).toolbar(.hidden, for: .tabBar)
            DenView().tag(AppTab.den).toolbar(.hidden, for: .tabBar)
            CollectionView().tag(AppTab.book).toolbar(.hidden, for: .tabBar)
        }
    }

    private var badges: [AppTab: Int] {
        [.trips: store.state.expeditions?.filter(\.isBack).count ?? 0]
    }

    /// The Wanderkin to reveal, if the next pending event is a hatch.
    private var hatchBinding: Binding<Wanderkin?> {
        Binding(
            get: {
                guard case let .eggHatched(_, kinID)? = store.pendingEvents.first else { return nil }
                return store.state.kin.first { $0.id == kinID }
            },
            set: { if $0 == nil, case .eggHatched? = store.pendingEvents.first { store.dismissEvent() } }
        )
    }

    @ViewBuilder private var banner: some View {
        if let event = store.pendingEvents.first, let text = bannerText(event) {
            HStack(spacing: 8) {
                Twinkle(pinch: 0.3).fill(theme.onAccent).frame(width: 14, height: 14)
                Text(text).font(.nunito(.headline, .extraBold))
            }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(theme.accent, in: Capsule()).foregroundStyle(theme.onAccent)
                .overlay(Capsule().strokeBorder(theme.line, lineWidth: theme.lineWidth))
                .shadow(color: .black.opacity(0.22), radius: 10, y: 6)
                .sensoryFeedback(.success, trigger: text)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task {
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { store.dismissEvent() }
                }
                .id(text)
        }
    }

    private func bannerText(_ event: GameEvent) -> String? {
        switch event {
        case .eggHatched: return nil
        case .giftEggArrived: return "A gift egg arrived for coming back!"
        case let .welcomeReward(rungID):
            let rung = store.engine.balance.welcomeTrail.first { $0.id == rungID }
            return rung.map { "Welcome Trail: \($0.title)!" }
        case let .expeditionReturned(tripID):
            let trip = store.state.expeditions?.first { $0.id == tripID }
            let kin = store.state.kin.first { $0.id == trip?.kinID }
            let name = kin?.name ?? kin.map { CreatureLibrary.displayName(for: $0.species) } ?? "A Wanderkin"
            return "\(name) is back from a trip! Open Trips to see what they found."
        case let .grewUp(kinID, stage):
            let kin = store.state.kin.first { $0.id == kinID }
            let name = kin?.name ?? kin.map { CreatureLibrary.displayName(for: $0.species) } ?? "Your buddy"
            return "\(name) grew up: now \(stage.title)!"
        }
    }
}
