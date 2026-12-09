import SwiftUI

/// The main screen: your walking buddy, today's steps, eggs on the way, and your collection.
struct HomeView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var showRigLab = false
    @State private var showDev = false
    @State private var showPair = false
    @State private var showElder = false
    @State private var showTrade = false
    @State private var showFriends = false
    @State private var showReminders = false
    @State private var cardKin: Wanderkin?
    @State private var giveSpecies = "owl"

    private var balance: GameBalance { store.engine.balance }
    /// The Welcome Trail card shows from the first egg until every rung is reached.
    private var engineHasOpenTrail: Bool {
        store.state.hasPickedStarter && store.engine.welcomeProgress(store.state).contains { !$0.done }
    }

    /// A display-only daily goal for the step ring (not a game rule).
    private let dailyGoal = 10_000

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    sheet
                }
            }
            .scrollIndicators(.hidden)
            .background(alignment: .top) {
                VStack(spacing: 0) { theme.skyTop.frame(height: 360); theme.page }.ignoresSafeArea()
            }
            .foregroundStyle(theme.text)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showRigLab) { RigLabView() }
            .sheet(isPresented: $showPair) { PairView() }
            .sheet(isPresented: $showElder) { ElderView() }
            .sheet(isPresented: $showTrade) { TradeView() }
            .sheet(isPresented: $showFriends) { FriendsView() }
            .sheet(isPresented: $showReminders) { RemindersSheet() }
            .sheet(item: $cardKin) { kin in CardView(kinID: kin.id) }
        }
    }

    // MARK: Header (the den, with your buddy standing in it)

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Wordmark(size: 32)
                Spacer(minLength: 4)
                StickerChip(text: (store.state.wallet ?? 0).formatted(), systemImage: "shoeprints.fill")
                    .accessibilityLabel("\((store.state.wallet ?? 0).formatted()) steps to spend")
                Menu {
                    Button("Friends", systemImage: "person.2.fill") { showFriends = true }
                    Button("Trade (practice)", systemImage: "arrow.left.arrow.right") { showTrade = true }
                    Button("Reminders", systemImage: "bell.fill") { showReminders = true }
                    Button("Rig Lab", systemImage: "figure.walk") { showRigLab = true }
                    Button(showDev ? "Hide dev tools" : "Show dev tools", systemImage: "hammer") { showDev.toggle() }
                } label: {
                    RoundIcon(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            Spacer(minLength: 0)
            stage
        }
        .frame(height: 380)
        .frame(maxWidth: .infinity)
        .background { DenBackdrop().ignoresSafeArea(edges: .top) }
    }

    /// Who stands on the hill: your buddy, or your first egg before anything has hatched.
    @ViewBuilder private var stage: some View {
        if let buddy = store.state.buddy {
            VStack(spacing: 0) {
                Nameplate(text: buddy.name ?? CreatureLibrary.displayName(for: buddy.species),
                          detail: "\(buddy.stage(balance).title) \(CreatureLibrary.title(for: buddy))",
                          star: buddy.isFirstKin)
                Button { cardKin = buddy } label: {
                    CreatureView(kin: buddy, animation: .walk, strolls: true, widthShare: 0.5, groundShare: 0.16)
                        .id(buddy.id)
                        .frame(height: 230)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(buddy.name ?? CreatureLibrary.displayName(for: buddy.species))'s card")
            }
            .padding(.bottom, 14)
        } else if let egg = store.state.eggs.first {
            VStack(spacing: 8) {
                Nameplate(text: egg.progress >= 0.75 ? "It's moving!" : "Your egg",
                          detail: "\(egg.stepsLeft.formatted()) steps to hatch", star: false)
                EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75)
                    .frame(height: 190)
            }
            .padding(.bottom, 40)
        }
    }

    // MARK: The page under the den

    private var sheet: some View {
        VStack(spacing: 16) {
            stepsRow
            if engineHasOpenTrail { WelcomeTrailCard() }
            if store.state.hasPickedStarter { DailyTrailCard() }
            if let buddy = store.state.buddy { buddyCard(buddy) }
            if !store.state.kin.isEmpty { RemindersPrompt() }
            ForEach(store.activeEvents) { event in eventCard(event) }
            if store.isOn("firsts"), !store.newFirsts.isEmpty {
                NewFirstBanner(keys: store.newFirsts) { withAnimation { store.newFirsts = [] } }
            }
            if let m = store.currentMigration { MigrationCard(migration: m, status: store.migrationStatus) }
            if store.skyEventsOn {
                let now = Date()
                if !store.skyNow.isEmpty { SkyEventBanner(kinds: store.skyNow, now: now) }
                SkyCalendarCard(upcoming: store.skyUpcoming)
            }
            if !store.state.eggs.isEmpty { eggsCard }
            if store.state.kin.count > 0 { collectionCard }
            if showDev { devCard }
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 18)
        .padding(.top, 22)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                SheetTop().fill(theme.page)
                if theme.isAtlas {
                    SheetTop().stroke(theme.line.opacity(0.6), lineWidth: 1)
                } else {
                    SheetTop().stroke(theme.line, lineWidth: 3)
                }
            }
        }
        .padding(.top, -30)
    }

    private var stepsRow: some View {
        HStack(spacing: 16) {
            StepRing(value: Double(store.stepsToday) / Double(dailyGoal))
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(text: "Today")
                Text(store.stepsToday.formatted())
                    .font(theme.number(46))
                    .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : theme.text)
                    .shadow(color: theme.isAtlas ? Theme.Palette.gold.opacity(0.4) : .clear, radius: 14)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text("steps of \(dailyGoal.formatted())").font(.nunito(.subheadline, .extraBold)).foregroundStyle(theme.muted)
                if let problem = store.stepProblem {
                    Text(problem).font(.nunito(.footnote, .bold)).foregroundStyle(Color(hex: 0xD2453A))
                }
            }
            Spacer(minLength: 0)
        }
        .animation(.spring(response: 0.4), value: store.stepsToday)
    }

    private func buddyCard(_ buddy: Wanderkin) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Walking buddy")
                Spacer()
                MorphTags(kin: buddy, stamps: store.state.stamps ?? [])
            }
            HStack(spacing: 0) {
                buddyStat(buddy.stepsTogether.formatted(), "steps together")
                buddyStat("\(max(1, (Calendar.current.dateComponents([.day], from: buddy.hatchedAt, to: Date()).day ?? 0) + 1))", "days")
                buddyStat(buddy.stage(balance).title, "stage")
            }
            growthBar(buddy)
            Button { cardKin = buddy } label: {
                Label("See \(buddy.name ?? "its") card", systemImage: "sparkles.rectangle.stack").frame(maxWidth: .infinity)
            }
            .buttonStyle(OutlineButtonStyle())
        }
        .padding().paperCard()
    }

    private func buddyStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(theme.number(22)).foregroundStyle(theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(label.uppercased()).font(.nunito(.caption2, .black)).tracking(1).foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func eventCard(_ event: LiveConfig.Event) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles").font(.title2).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title).heading(.title3)
                Text(event.blurb).font(.nunito(.subheadline))
                Text("Until \(event.ends.formatted(date: .abbreviated, time: .omitted))")
                    .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding().paperCard()
    }

    private var eggsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Eggs").heading(.title3)
            ForEach(store.state.eggs) { egg in
                HStack(spacing: 14) {
                    EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75).frame(width: 64)
                        // Nearly there: a warm glow behind the egg.
                        .background {
                            if egg.progress >= 0.75 {
                                Circle().fill(RadialGradient(colors: [Theme.Palette.gold.opacity(0.55), .clear], center: .center,
                                                             startRadius: 0, endRadius: 40))
                                    .frame(width: 84, height: 84)
                                    .modifier(NeonPulse(color: Theme.Palette.gold, active: true))
                            }
                        }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(eggTitle(egg)).font(.nunito(.headline, .black))
                        ThemedBar(value: egg.progress, height: 14)
                        Text("\(egg.steps.formatted()) / \(egg.stepsRequired.formatted()) steps")
                            .font(.nunito(.caption)).foregroundStyle(theme.muted)
                        if let lean = pairingLean(egg) {
                            Text(lean).font(.nunito(.caption)).foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
        .padding().paperCard()
    }

    private func rarityOf(_ kin: Wanderkin) -> Rarity { CreatureLibrary.catalog.info(kin.species)?.rarity ?? .common }

    private var collectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your Wanderkin").heading(.title3)
                Spacer()
                if !store.engine.elderCandidates(store.state).isEmpty {
                    Button("Elder", systemImage: "crown") { showElder = true }
                        .buttonStyle(OutlineButtonStyle())
                }
                if store.state.kin.count >= 2 {
                    Button("Pair", systemImage: "heart.circle") { showPair = true }
                        .buttonStyle(InkButtonStyle(compact: true))
                }
            }
            Text("Tap one to see its card.").font(.nunito(.caption)).foregroundStyle(theme.muted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                ForEach(store.state.kin) { kin in
                    Button { cardKin = kin } label: {
                        VStack(spacing: 4) {
                            CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(height: 80)
                            Text(kin.name ?? CreatureLibrary.displayName(for: kin.species))
                                .font(.nunito(.caption, .bold)).lineLimit(1)
                            Text(kin.stage(balance).title).font(.nunito(.caption2)).foregroundStyle(theme.muted)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(rarityOf(kin).color.opacity(kin.id == store.state.buddyID ? 0.28 : 0.14), in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(rarityOf(kin).color.opacity(0.7), lineWidth: 2.5))
                        .modifier(NeonPulse(color: rarityOf(kin).color, active: kin.morph != nil || rarityOf(kin) == .mythic))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding().paperCard()
    }

    private var devCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dev tools (prototype only)").font(.nunito(.headline, .bold))
            HStack {
                Button("+500 steps") { store.addDevSteps(500) }
                Button("+5,000") { store.addDevSteps(5_000) }
                Button("+1,000 in a party of 3") { store.addDevSteps(1_000, partySize: 3) }
            }
            Button("Skip to tomorrow (gift egg)") { store.devMakeItTomorrow() }
            Button(store.skyEventsOn ? "Turn sky events off" : "Turn sky events on (preview)") {
                store.devSetSkyEvents(!store.skyEventsOn)
            }
            Button(store.isOn("kinWeb") ? "Turn Kin Web off" : "Turn Kin Web on (preview)") {
                store.devSetFlag("kinWeb", !store.isOn("kinWeb"))
            }
            Button(store.isOn("firsts") ? "Turn world firsts off" : "Turn world firsts + migration on (preview)") {
                let on = !store.isOn("firsts")
                store.devSetFlag("firsts", on)
                store.devSetFlag("migration", on)
                Task { await store.refreshCommunity(force: true) }
            }
            HStack {
                Picker("Animal", selection: $giveSpecies) {
                    ForEach(devSpeciesChoices, id: \.self) { Text(CreatureLibrary.displayName(for: $0)).tag($0) }
                }
                Button("Give") { store.devGive(giveSpecies) }
            }
            HStack {
                Button("Give Shadow") { store.devGive(giveSpecies, morph: .shadow) }
                Button("Cloud") { store.devGive(giveSpecies, morph: .cloud) }
                Button("Starlit") { store.devGive(giveSpecies, morph: .starlit) }
                Button("Carrier") { store.devGive(giveSpecies, carried: .shadow) }
            }
            Button("Reset game", role: .destructive) { store.resetGame() }
        }
        .buttonStyle(OutlineButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
    }

    private var devSpeciesChoices: [String] {
        let c = CreatureLibrary.catalog
        return c.base.map(\.id) + c.hybrids.map(\.id)
    }

    private func eggTitle(_ egg: Egg) -> String {
        switch egg.kind {
        case .gift: return "Gift egg"
        case .starter: return "Mystery egg"
        case .pairing: return "Pairing egg"
        }
    }

    /// "Leaning Owlcat · walked 1,200 with Biscuit, 800 with Pip"
    private func pairingLean(_ egg: Egg) -> String? {
        guard case let .pairing(a, b, ifA, ifB) = egg.kind else { return nil }
        func label(_ id: UUID) -> String {
            let k = store.state.kin.first { $0.id == id }
            return k?.name ?? k.map { CreatureLibrary.displayName(for: $0.species) } ?? "?"
        }
        let sa = egg.stepsWithParent?[a] ?? 0, sb = egg.stepsWithParent?[b] ?? 0
        let lean = ifA == ifB ? "Hatching \(CreatureLibrary.displayName(for: ifA))"
                              : "Leaning \(CreatureLibrary.displayName(for: egg.leadingResult ?? ifA))"
        return "\(lean) · walked \(sa.formatted()) with \(label(a)), \(sb.formatted()) with \(label(b))"
    }

    private func growthBar(_ kin: Wanderkin) -> some View {
        let stage = kin.stage(balance)
        let (from, to): (Int, Int?) = switch stage {
        case .baby: (0, balance.youngAtSteps)
        case .young: (balance.youngAtSteps, balance.grownAtSteps)
        default: (balance.grownAtSteps, nil)
        }
        return Group {
            if let to {
                VStack(spacing: 4) {
                    ThemedBar(value: Double(kin.stepsTogether - from) / Double(to - from), color: theme.good)
                    Text("\((to - kin.stepsTogether).formatted()) steps together until it grows")
                        .font(.nunito(.caption)).foregroundStyle(theme.muted)
                }
            } else {
                Text("Fully grown").font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
        }
    }
}

/// A still picture of a Wanderkin, assembled from its parts (cheaper than a live scene per grid cell).
struct CreatureThumbnail: View {
    let species: String
    var morph: Morph? = nil
    var coat: String? = nil
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear }
        }
        .task(id: "\(species)-\(morph?.rawValue ?? "")-\(coat ?? "")") {
            image = Self.image(species: species, morph: morph, coat: coat)
        }
        // A picture of the animal; the name is always shown beside it, so VoiceOver skips the picture.
        .accessibilityHidden(true)
    }

    private static var cache: [String: UIImage] = [:]

    /// The still picture, recolored for a morph (or in its coat); nil if there's no art yet.
    static func image(species: String, morph: Morph?, coat: String? = nil) -> UIImage? {
        guard let art = CreatureLibrary.artSpecies(for: species) else { return nil }
        let folder = CreatureLibrary.partsFolder(art, coat: CreatureLibrary.usableCoat(coat, species: species, art: art), morph: morph)
        return render(art, folder: folder).map { MorphLook.recolor($0, morph: morph) }
    }

    static func render(_ species: String, folder: String? = nil) -> UIImage? {
        let folder = folder ?? "Creatures/\(species)"
        if let hit = cache[folder] { return hit }
        guard let spec = try? CreatureLibrary.loadSpec(species),
              let rig = try? CreatureLibrary.loadRig(spec.rig) else { return nil }
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { _ in
            for part in rig.drawOrder where part != .eyesClosed {
                guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: folder)
                        ?? Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: "Creatures/\(species)"),
                      let p = UIImage(contentsOfFile: url.path) else { continue }
                p.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        cache[folder] = img
        return img
    }
}

/// Small badges for rare traits: "Shadow", "Starlit Eclipse · Orion", "Carries Cloud", "First Kin".
struct MorphTags: View {
    let kin: Wanderkin
    /// Account stamps (Welcome Trail "trailblazer"), shown on the First Kin.
    var stamps: [String] = []
    var body: some View {
        HStack(spacing: 6) {
            if kin.isFirstKin { tag("First Kin", Theme.Palette.sunset) }
            if kin.isFirstKin, stamps.contains("trailblazer") { tag("Trailblazer", Theme.Palette.sage) }
            if let m = kin.morph {
                tag(m == .starlit ? "Starlit Eclipse" + (kin.constellation.map { " · \($0)" } ?? "") : m.title,
                    m == .cloud ? Color(red: 0.55, green: 0.65, blue: 0.8) : .purple)
            }
            if let c = kin.carried { tag(c.title, .gray) }
            if kin.morph == nil, let coat = CreatureLibrary.coatCatalog?.coat(kin.coat, species: kin.species), coat.tier != .common {
                tag(coat.tier == .superRare ? "Super rare coat" : "Rare coat", Theme.Palette.sage)
            }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.nunito(.caption, .bold)).padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule()).foregroundStyle(color)
    }
}
