import SpriteKit
import SwiftUI

/// Drop-in SwiftUI view that shows one animated Wanderkin.
struct CreatureView: View {
    let species: String
    var animation: AnimationName = .idle
    var strolls = false
    var widthShare: CGFloat = 0.85
    var groundShare: CGFloat = 0.1
    var transparent = true
    var morph: Morph? = nil
    var coat: String? = nil
    var carried: Carried? = nil
    var starSeed: UInt64? = nil
    var constellation: String? = nil

    @State private var scene = CreatureScene(size: CGSize(width: 300, height: 300))

    var body: some View {
        Group {
            if CreatureLibrary.artSpecies(for: species) == nil {
                MysterySilhouette()
            } else {
                sprite
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(.isImage)
    }

    /// "Shadow Fox", "Starlit Eclipse Owlcat"
    private var accessibilityName: String {
        (morph.map { $0.title + " " } ?? "") + CreatureLibrary.displayName(for: species)
    }

    private var sprite: some View {
        SpriteView(scene: scene, options: transparent ? [.allowsTransparency] : [])
            .onAppear(perform: configure)
            .onChange(of: species) { _, _ in configure() }
            .onChange(of: morph) { _, _ in configure() }
            .onChange(of: coat) { _, _ in configure() }
            .onChange(of: animation) { _, a in scene.play(a) }
    }

    private func configure() {
        if transparent { scene.makeTransparent() }
        scene.strolls = strolls
        scene.creatureWidthShare = widthShare
        scene.groundShare = groundShare
        scene.presence = CreatureLibrary.presence(for: species)
        guard let art = CreatureLibrary.artSpecies(for: species) else { return }
        // A coat only applies to the species' own art (not when a hybrid borrows it).
        scene.showCreature(named: art, playing: animation, morph: morph, coat: CreatureLibrary.usableCoat(coat, species: species, art: art), carried: carried,
                           starSeed: starSeed, constellation: constellation)
    }
}

/// Stand-in for a Wanderkin whose art doesn't exist yet.
struct MysterySilhouette: View {
    var body: some View {
        Image(systemName: "questionmark.circle.fill")
            .resizable().scaledToFit().padding(30)
            .foregroundStyle(Color(red: 0.55, green: 0.45, blue: 0.7).opacity(0.6))
    }
}

extension CreatureView {
    /// A view of one owned Wanderkin, with its morph.
    init(kin: Wanderkin, animation: AnimationName = .idle, strolls: Bool = false,
         widthShare: CGFloat = 0.85, groundShare: CGFloat = 0.1) {
        self.init(species: kin.species, animation: animation, strolls: strolls, widthShare: widthShare,
                  groundShare: groundShare, morph: kin.morph, coat: kin.coat, carried: kin.carried,
                  starSeed: kin.starSeed, constellation: kin.constellation)
    }
}
