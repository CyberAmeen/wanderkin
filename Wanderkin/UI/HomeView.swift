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
    @State private var cardKin: Wanderkin?
    @State private var giveSpecies = "owl"

    private var balance: GameBalance { store.engine.balance }
    /// The Welcome Trail card shows from the first egg until every rung is reached.
    private var engineHasOpenTrail: Bool {
        store.state.hasPickedStarter && store.engine.welcomeProgress(store.state).contains { !$0.done }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ForEach(store.activeEvents) { event in eventCard(event) }
                    buddyCard
                    if engineHasOpenTrail { WelcomeTrailCard() }
                    stepsCard
                    if !store.state.eggs.isEmpty { eggsCard }
                    if store.state.kin.count > 0 { collectionCard }
                    if showDev { devCard }
                }
                .padding()
            }
            .themedPage()
            .navigationTitle("Wanderkin")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Friends", systemImage: "person.2.fill") { showFriends = true }
                        Button("Trade (practice)", systemImage: "arrow.left.arrow.right") { showTrade = true }
                        Button("Rig Lab", systemImage: "figure.walk") { showRigLab = true }
                        Button(showDev ? "Hide dev tools" : "Show dev tools", systemImage: "hammer") { showDev.toggle() }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(isPresented: $showRigLab) { RigLabView() }
            .sheet(isPresented: $showPair) { PairView() }
            .sheet(isPresented: $showElder) { ElderView() }
            .sheet(isPresented: $showTrade) { TradeView() }
            .sheet(isPresented: $showFriends) { FriendsView() }
            .sheet(item: $cardKin) { kin in CardView(kinID: kin.id) }
        }
    }

    // MARK: Cards

    @ViewBuilder private var buddyCard: some View {
        if let buddy = store.state.buddy {
            VStack(spacing: 6) {
                CreatureView(kin: buddy, animation: .walk, strolls: true, widthShare: 0.62, groundShare: 0.3)
                    .id(buddy.id)
                    .frame(height: 230)
                HStack(spacing: 8) {
                    Text(buddy.name ?? CreatureLibrary.displayName(for: buddy.species)).heading(.title2)
                    if buddy.isFirstKin {
                        Label("First Kin", systemImage: "star.circle.fill").labelStyle(.iconOnly).foregroundStyle(.tint)
                    }
                }
                Text("\(buddy.stage(balance).title) \(CreatureLibrary.title(for: buddy)) · walking buddy")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                MorphTags(kin: buddy, stamps: store.state.stamps ?? [])
                growthBar(buddy)
            }
            .padding().paperCard()
        } else if let egg = store.state.eggs.first {
            VStack(spacing: 10) {
                EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75)
                    .frame(height: 220)
                Text(egg.progress >= 0.75 ? "It's moving!" : "Your egg is waiting for steps")
                    .heading(.title3)
                Text("\(egg.stepsLeft.formatted()) steps to hatch").foregroundStyle(theme.muted)
            }
            .frame(maxWidth: .infinity)
            .padding().paperCard()
        }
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

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            Text("\(store.stepsToday.formatted()) steps").font(.nunito(.largeTitle, .extraBold))
            if let problem = store.stepProblem {
                Text(problem).font(.nunito(.footnote)).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
    }

    private var eggsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Eggs").font(.nunito(.headline, .bold))
            ForEach(store.state.eggs) { egg in
                HStack(spacing: 14) {
                    EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75).frame(width: 64)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(eggTitle(egg)).font(.nunito(.subheadline, .bold))
                        ThemedBar(value: egg.progress)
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

    private var collectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your Wanderkin").font(.nunito(.headline, .bold))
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
                        .background(kin.id == store.state.buddyID ? theme.highlight : theme.tile,
                                    in: RoundedRectangle(cornerRadius: 14))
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
        .padding(.horizontal)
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
