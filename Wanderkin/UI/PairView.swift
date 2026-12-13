import SwiftUI

/// Choose two Wanderkin to pair. Shows both possible results and how to steer between them.
struct PairView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var first: UUID?
    @State private var second: UUID?
    @State private var error: String?

    private var catalog: SpeciesCatalog { CreatureLibrary.catalog }
    private var available: [Wanderkin] { store.state.kin.filter { !store.busyParents.contains($0.id) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenTitle(title: "Pair", subtitle: "Pick two. Whichever one you walk with more while the egg incubates gives the baby its body shape.")
                    pairStrip

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(available) { kin in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { toggle(kin.id) }
                            } label: {
                                let color = rarity(kin.species).color
                                VStack(spacing: 4) {
                                    CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(height: 70)
                                    Text(kin.name ?? CreatureLibrary.displayName(for: kin.species))
                                        .font(.nunito(.caption, .black)).lineLimit(1)
                                }
                                .padding(8).frame(maxWidth: .infinity)
                                .background(color.opacity(isSelected(kin.id) ? 0.3 : 0.12), in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(isSelected(kin.id) ? color : color.opacity(0.4),
                                                                                         lineWidth: isSelected(kin.id) ? 3.5 : 2))
                                .overlay(alignment: .topTrailing) {
                                    if let n = slot(kin.id) {
                                        Text("\(n)").font(.nunito(.caption, .black)).foregroundStyle(.white)
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(color).overlay(Circle().stroke(Theme.Palette.ink, lineWidth: 2)))
                                            .offset(x: 6, y: -6)
                                            .transition(.scale)
                                    }
                                }
                                .buddyMark(kin.id == store.state.buddyID)
                                .scaleEffect(isSelected(kin.id) ? 1.04 : 1)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let a = kin(first), let b = kin(second) {
                        outcome(a, b)
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.nunito(.footnote)) }
                }
                .padding()
            }
            .themedPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    @ViewBuilder
    private func outcome(_ a: Wanderkin, _ b: Wanderkin) -> some View {
        let nameA = a.name ?? CreatureLibrary.displayName(for: a.species)
        let nameB = b.name ?? CreatureLibrary.displayName(for: b.species)
        VStack(alignment: .leading, spacing: 12) {
            switch catalog.pairingOutcome(a.species, b.species) {
            case let .hybrid(ifA, ifB):
                Text("This egg will hatch one of:").font(.nunito(.headline, .bold))
                HStack(spacing: 12) {
                    resultTile(ifB, caption: "Walk more with \(nameB)")
                    resultTile(ifA, caption: "Walk more with \(nameA)")
                }
                startButton(a, b, steps: store.engine.balance.pairingEggSteps(max(ifA.rarity, ifB.rarity)))
            case let .mythic(m):
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text("A secret recipe!")
                }
                .font(.nunito(.headline, .black)).foregroundStyle(Rarity.mythic.color)
                .modifier(NeonPulse(color: Rarity.mythic.color, active: true))
                resultTile(m, caption: m.note ?? "Mythic")
                startButton(a, b, steps: store.engine.balance.pairingEggSteps(.mythic))
            case let .notAllowed(reason):
                Text(reason).foregroundStyle(theme.muted)
            }
        }
        .padding().paperCard(radius: 18)
    }

    private func resultTile(_ info: SpeciesInfo, caption: String) -> some View {
        VStack(spacing: 4) {
            CreatureThumbnail(species: info.id).frame(height: 90)
            Text(info.name).font(.nunito(.subheadline, .black))
            RarityChip(rarity: info.rarity)
            Text(caption).font(.nunito(.caption2, .bold)).multilineTextAlignment(.center).foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(info.rarity.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(info.rarity.color.opacity(0.6), lineWidth: 2))
    }

    private func startButton(_ a: Wanderkin, _ b: Wanderkin, steps: Int) -> some View {
        Button {
            if let message = store.startPairing(a.id, b.id) { error = message } else { dismiss() }
        } label: {
            Text("Start pairing egg · \(steps.formatted()) steps").frame(maxWidth: .infinity)
        }
        .buttonStyle(InkButtonStyle())
    }

    /// The two picks side by side with a heart between them (empty slots until chosen).
    private var pairStrip: some View {
        HStack(spacing: 14) {
            pick(kin(first))
            Image(systemName: "heart.fill").font(.system(size: 22, weight: .black)).foregroundStyle(Color(hex: 0xFF7EB6))
                .scaleEffect(first != nil && second != nil ? 1.25 : 0.9)
                .animation(.spring(response: 0.3, dampingFraction: 0.4), value: second)
            pick(kin(second))
        }
        .frame(maxWidth: .infinity)
        .padding(12).paperCard(radius: 22)
    }

    private func pick(_ k: Wanderkin?) -> some View {
        ZStack {
            Circle().fill(theme.tile)
            Circle().strokeBorder(k.map { rarity($0.species).color } ?? theme.line.opacity(0.5),
                                  style: StrokeStyle(lineWidth: 3, dash: k == nil ? [6, 5] : []))
            if let k {
                CreatureThumbnail(species: k.species, morph: k.morph, coat: k.coat).padding(10).transition(.scale)
            } else {
                Image(systemName: "plus").font(.title2.weight(.black)).foregroundStyle(theme.muted.opacity(0.6))
            }
        }
        .frame(width: 96, height: 96)
    }

    private func rarity(_ species: String) -> Rarity { catalog.info(species)?.rarity ?? .common }
    private func slot(_ id: UUID) -> Int? { id == first ? 1 : id == second ? 2 : nil }

    private func kin(_ id: UUID?) -> Wanderkin? { store.state.kin.first { $0.id == id } }
    private func isSelected(_ id: UUID) -> Bool { id == first || id == second }

    private func toggle(_ id: UUID) {
        error = nil
        if first == id { first = second; second = nil }
        else if second == id { second = nil }
        else if first == nil { first = id }
        else if second == nil { second = id }
        else { first = second; second = id }
    }
}
