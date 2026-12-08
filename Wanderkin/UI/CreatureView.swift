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

    @State private var scene = CreatureScene(size: CGSize(width: 300, height: 300))

    var body: some View {
        SpriteView(scene: scene, options: transparent ? [.allowsTransparency] : [])
            .onAppear(perform: configure)
            .onChange(of: species) { _, _ in configure() }
            .onChange(of: animation) { _, a in scene.play(a) }
    }

    private func configure() {
        if transparent { scene.makeTransparent() }
        scene.strolls = strolls
        scene.creatureWidthShare = widthShare
        scene.groundShare = groundShare
        scene.showCreature(named: species, playing: animation)
    }
}
