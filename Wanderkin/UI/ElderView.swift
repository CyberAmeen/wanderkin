import SwiftUI

/// Merge four Grown Wanderkin of one species into an Elder. The first one you tap is the keeper:
/// it becomes the Elder and keeps its name and look; the other three join it for good.
struct ElderView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [UUID] = []
    @State private var confirm = false
    @State private var made: Wanderkin?
    @State private var error: String?

    private var groups: [(String, [Wanderkin])] {
        store.engine.elderCandidates(store.state).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let made {
                        VStack(spacing: 14) {
                            CreatureView(kin: made, animation: .happy).frame(height: 260)
                                .frame(maxWidth: .infinity)
                                .background { SunRays(color: theme.accent).frame(width: 520, height: 520) }
                                .clipped()
                            SectionLabel(text: "Elder")
                            Text("\(made.name ?? CreatureLibrary.displayName(for: made.species)) is an Elder now!")
                                .heading(.title2).multilineTextAlignment(.center)
                            Button("Wonderful") { dismiss() }.buttonStyle(InkButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Text("Four Grown Wanderkin of the same kind can become one Elder. Tap the one to keep first: it keeps its name and look, and the other three join it for good.")
                            .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                        if groups.isEmpty {
                            Text("You need four Grown of the same kind (not on a trip or looking after an egg).")
                                .font(.nunito(.subheadline))
                        }
                        if !progress.isEmpty { progressCard }
                        ForEach(groups, id: \.0) { species, kin in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(CreatureLibrary.displayName(for: species)).heading(.title3)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                                    ForEach(kin) { k in tile(k) }
                                }
                            }
                            .padding().paperCard()
                        }
                        if let error { Text(error).foregroundStyle(.red).font(.nunito(.footnote)) }
                        Button("Make an Elder (\(picked.count)/4)") { confirm = true }
                            .buttonStyle(InkButtonStyle())
                            .disabled(picked.count != 4)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding()
            }
            .themedPage()
            .navigationTitle("Elder")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog("The three you didn't keep will join the Elder and leave your collection. This can't be undone.",
                                isPresented: $confirm, titleVisibility: .visible) {
                Button("Make the Elder") { merge() }
            }
        }
    }

    private var progress: [GameEngine.ElderProgress] { Array(store.engine.elderProgress(store.state).prefix(6)) }

    /// Kinds on the way: four pips, filled for each Grown one.
    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("On the way").heading(.title3)
            ForEach(progress, id: \.species) { p in
                HStack(spacing: 12) {
                    CreatureThumbnail(species: p.species, morph: nil, coat: nil).frame(width: 44, height: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(CreatureLibrary.displayName(for: p.species)).font(.nunito(.headline, .black))
                        Text(p.growing > 0 ? "\(p.grown) of 4 Grown, \(p.growing) still growing" : "\(p.grown) of 4 Grown")
                            .font(.nunito(.caption)).foregroundStyle(theme.muted)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle().fill(i < p.grown ? theme.accent : theme.tile)
                                .overlay(Circle().strokeBorder(theme.line, lineWidth: 1))
                                .frame(width: 12, height: 12)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding().paperCard()
    }

    private func tile(_ k: Wanderkin) -> some View {
        let index = picked.firstIndex(of: k.id)
        return Button {
            error = nil
            if let index { picked.remove(at: index) }
            else if picked.count < 4, picked.allSatisfy({ id in store.state.kin.first { $0.id == id }?.species == k.species }) {
                picked.append(k.id)
            }
        } label: {
            VStack(spacing: 4) {
                CreatureThumbnail(species: k.species, morph: k.morph, coat: k.coat).frame(height: 70)
                Text(k.name ?? CreatureLibrary.displayName(for: k.species)).font(.nunito(.caption, .bold)).lineLimit(1)
                Text(index == 0 ? "Keeper" : index != nil ? "Joins" : " ")
                    .font(.nunito(.caption2, .extraBold)).foregroundStyle(.tint)
            }
            .padding(8).frame(maxWidth: .infinity)
            .background(index != nil ? theme.highlight : theme.tile, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(index != nil ? theme.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    private func merge() {
        guard picked.count == 4 else { return }
        switch store.mergeIntoElder(keeper: picked[0], others: Array(picked.dropFirst())) {
        case .success(let elder): withAnimation { made = elder }; Feedback.play(.elder)
        case .failure(.firstKinMustBeKeeper): error = "Your First Kin is one of them, so it has to be the keeper. Tap it first."
        case .failure: error = "Those four can't become an Elder right now."
        }
    }
}
