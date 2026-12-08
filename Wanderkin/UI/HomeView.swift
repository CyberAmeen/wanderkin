import SwiftUI

/// The main screen: your walking buddy, today's steps, eggs on the way, and your collection.
struct HomeView: View {
    @Environment(GameStore.self) private var store
    @State private var showRigLab = false
    @State private var showDev = false
    @State private var showPair = false
    @State private var cardKin: Wanderkin?
    @State private var giveSpecies = "owl"

    private var balance: GameBalance { store.engine.balance }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    buddyCard
                    stepsCard
                    if !store.state.eggs.isEmpty { eggsCard }
                    if store.state.kin.count > 0 { collectionCard }
                    if showDev { devCard }
                }
                .padding()
            }
            .background(Color(red: 250 / 255, green: 246 / 255, blue: 238 / 255).ignoresSafeArea())
            .navigationTitle("Wanderkin")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Rig Lab", systemImage: "figure.walk") { showRigLab = true }
                        Button(showDev ? "Hide dev tools" : "Show dev tools", systemImage: "hammer") { showDev.toggle() }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(isPresented: $showRigLab) { RigLabView() }
            .sheet(isPresented: $showPair) { PairView() }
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
                    Text(buddy.name ?? CreatureLibrary.displayName(for: buddy.species)).font(.title2.bold())
                    if buddy.isFirstKin {
                        Label("First Kin", systemImage: "star.circle.fill").labelStyle(.iconOnly).foregroundStyle(.orange)
                    }
                }
                Text("\(buddy.stage(balance).title) \(buddy.title(speciesName: CreatureLibrary.displayName(for: buddy.species))) · walking buddy")
                    .font(.subheadline).foregroundStyle(.secondary)
                MorphTags(kin: buddy)
                growthBar(buddy)
            }
            .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
        } else if let egg = store.state.eggs.first {
            VStack(spacing: 10) {
                EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75)
                    .frame(height: 220)
                Text(egg.progress >= 0.75 ? "It's moving!" : "Your egg is waiting for steps")
                    .font(.title3.bold())
                Text("\(egg.stepsLeft.formatted()) steps to hatch").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today").font(.subheadline).foregroundStyle(.secondary)
            Text("\(store.stepsToday.formatted()) steps").font(.system(size: 34, weight: .heavy, design: .rounded))
            if let problem = store.stepProblem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private var eggsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Eggs").font(.headline)
            ForEach(store.state.eggs) { egg in
                HStack(spacing: 14) {
                    EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75).frame(width: 64)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(eggTitle(egg)).font(.subheadline.bold())
                        ProgressView(value: egg.progress).tint(.orange)
                        Text("\(egg.steps.formatted()) / \(egg.stepsRequired.formatted()) steps")
                            .font(.caption).foregroundStyle(.secondary)
                        if let lean = pairingLean(egg) {
                            Text(lean).font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
        .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private var collectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your Wanderkin").font(.headline)
                Spacer()
                if store.state.kin.count >= 2 {
                    Button("Pair", systemImage: "heart.circle") { showPair = true }
                        .buttonStyle(.borderedProminent).tint(.orange)
                }
            }
            Text("Tap one to see its card.").font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                ForEach(store.state.kin) { kin in
                    Button { cardKin = kin } label: {
                        VStack(spacing: 4) {
                            CreatureThumbnail(species: kin.species, morph: kin.morph).frame(height: 80)
                            Text(kin.name ?? CreatureLibrary.displayName(for: kin.species))
                                .font(.caption.bold()).lineLimit(1)
                            Text(kin.stage(balance).title).font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(kin.id == store.state.buddyID ? Color.orange.opacity(0.15) : Color(.secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private var devCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dev tools (prototype only)").font(.headline)
            HStack {
                Button("+500 steps") { store.addDevSteps(500) }
                Button("+5,000") { store.addDevSteps(5_000) }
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
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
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
                    ProgressView(value: Double(kin.stepsTogether - from), total: Double(to - from)).tint(.green)
                    Text("\((to - kin.stepsTogether).formatted()) steps together until it grows")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Fully grown").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }
}

/// A still picture of a Wanderkin, assembled from its parts (cheaper than a live scene per grid cell).
struct CreatureThumbnail: View {
    let species: String
    var morph: Morph? = nil
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear }
        }
        .task(id: "\(species)-\(morph?.rawValue ?? "")") {
            image = Self.image(species: species, morph: morph)
        }
    }

    private static var cache: [String: UIImage] = [:]

    /// The still picture, recolored for a morph; nil if there's no art yet.
    static func image(species: String, morph: Morph?) -> UIImage? {
        CreatureLibrary.artSpecies(for: species).flatMap(render).map { MorphLook.recolor($0, morph: morph) }
    }

    static func render(_ species: String) -> UIImage? {
        if let hit = cache[species] { return hit }
        guard let spec = try? CreatureLibrary.loadSpec(species),
              let rig = try? CreatureLibrary.loadRig(spec.rig) else { return nil }
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { _ in
            for part in rig.drawOrder where part != .eyesClosed {
                guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png",
                                                subdirectory: "Creatures/\(species)"),
                      let p = UIImage(contentsOfFile: url.path) else { continue }
                p.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        cache[species] = img
        return img
    }
}

/// Small badges for rare traits: "Shadow", "Starlit Eclipse · Orion", "Carries Cloud", "First Kin".
struct MorphTags: View {
    let kin: Wanderkin
    var body: some View {
        HStack(spacing: 6) {
            if kin.isFirstKin { tag("First Kin", .orange) }
            if let m = kin.morph {
                tag(m == .starlit ? "Starlit Eclipse" + (kin.constellation.map { " · \($0)" } ?? "") : m.title,
                    m == .cloud ? Color(red: 0.55, green: 0.65, blue: 0.8) : .purple)
            }
            if let c = kin.carried { tag(c.title, .gray) }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule()).foregroundStyle(color)
    }
}
