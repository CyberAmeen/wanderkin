import SwiftUI

/// Choose two Wanderkin to pair. Shows both possible results and how to steer between them.
struct PairView: View {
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
                    Text("Pick two Wanderkin. Walk with them while the egg incubates: whichever one you walk with more gives the baby its body shape.")
                        .font(.subheadline).foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(available) { kin in
                            Button { toggle(kin.id) } label: {
                                VStack(spacing: 4) {
                                    CreatureThumbnail(species: kin.species).frame(height: 70)
                                    Text(kin.name ?? CreatureLibrary.displayName(for: kin.species))
                                        .font(.caption.bold()).lineLimit(1)
                                }
                                .padding(8).frame(maxWidth: .infinity)
                                .background(isSelected(kin.id) ? Color.orange.opacity(0.2) : Color(.secondarySystemBackground),
                                            in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(isSelected(kin.id) ? .orange : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let a = kin(first), let b = kin(second) {
                        outcome(a, b)
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                }
                .padding()
            }
            .navigationTitle("Pair")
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
                Text("This egg will hatch one of:").font(.headline)
                HStack(spacing: 12) {
                    resultTile(ifB, caption: "Walk more with \(nameB)")
                    resultTile(ifA, caption: "Walk more with \(nameA)")
                }
                startButton(a, b, steps: store.engine.balance.pairingEggSteps(max(ifA.rarity, ifB.rarity)))
            case let .mythic(m):
                Text("A secret recipe!").font(.headline).foregroundStyle(.purple)
                resultTile(m, caption: m.note ?? "Mythic")
                startButton(a, b, steps: store.engine.balance.pairingEggSteps(.mythic))
            case let .notAllowed(reason):
                Text(reason).foregroundStyle(.secondary)
            }
        }
        .padding().background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private func resultTile(_ info: SpeciesInfo, caption: String) -> some View {
        VStack(spacing: 4) {
            CreatureThumbnail(species: info.id).frame(height: 90)
            Text(info.name).font(.subheadline.bold())
            Text(info.rarity.title).font(.caption).foregroundStyle(.secondary)
            Text(caption).font(.caption2).multilineTextAlignment(.center).foregroundStyle(.orange)
        }
        .frame(maxWidth: .infinity)
        .padding(8).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func startButton(_ a: Wanderkin, _ b: Wanderkin, steps: Int) -> some View {
        Button {
            if let message = store.startPairing(a.id, b.id) { error = message } else { dismiss() }
        } label: {
            Text("Start pairing egg · \(steps.formatted()) steps").font(.headline)
                .frame(maxWidth: .infinity).padding()
                .background(Color.orange).foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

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
