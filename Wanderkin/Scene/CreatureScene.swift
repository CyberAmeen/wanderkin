import SpriteKit

/// The den test scene: one creature on a ground line. Tap it to make it happy.
final class CreatureScene: SKScene {
    private(set) var creature: CreatureNode?
    /// Drawn area of the current creature on its canvas (canvas units, y down).
    private var contentBounds: CGRect?
    private var lastTime: TimeInterval = 0
    private var currentTime: TimeInterval = 0
    /// When true, the walk animation moves across the screen and turns at the edges.
    var strolls = true
    var showsPivots = false { didSet { creature?.showsPivots = showsPivots } }
    /// Tells SwiftUI when the animation changed on its own (happy finished, etc).
    var onAnimationChange: ((AnimationName) -> Void)?
    var onError: ((String) -> Void)?

    /// Creature width on screen, as a share of the scene width.
    var creatureWidthShare: CGFloat = 0.85 { didSet { layoutCreature() } }
    /// Rarity size boost on top of the width share (mythics 1.2); the fit-to-view clamps still win.
    var presence: CGFloat = 1 { didSet { layoutCreature() } }
    /// Where the feet sit, as a share of the scene height below the middle.
    var groundShare: CGFloat = 0.1 { didSet { layoutCreature() } }
    /// Tapping the creature makes it happy.
    var tapToCheer = true

    /// A clear background, for placing the creature over SwiftUI content.
    func makeTransparent() {
        backgroundColor = .clear
        view?.allowsTransparency = true
    }

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = UIColor(red: 250 / 255, green: 246 / 255, blue: 238 / 255, alpha: 1)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func showCreature(named name: String, playing animation: AnimationName, morph: Morph? = nil, coat: String? = nil,
                      carried: Carried? = nil, starSeed: UInt64? = nil, constellation: String? = nil) {
        do {
            let spec = try CreatureLibrary.loadSpec(name)
            let rig = try CreatureLibrary.loadRig(spec.rig)
            let textures = try CreatureLibrary.textures(for: spec, rig: rig, morph: morph, coat: coat)
            creature?.removeFromParent()
            let node = CreatureNode(spec: spec, rig: rig, textures: textures)
            contentBounds = CreatureLibrary.contentBounds(species: spec.name, textures: textures, canvas: CGFloat(spec.canvas))
            node.showsPivots = showsPivots
            if morph == .starlit { node.addStarFreckles(seed: starSeed ?? 1, constellation: constellation) }
            node.tintEyes(morph: morph, carried: carried)
            node.animator.onAutoChange = { [weak self] name in self?.onAnimationChange?(name) }
            addChild(node)
            creature = node
            layoutCreature()
            node.play(animation, at: currentTime)
        } catch {
            onError?("\(error)")
        }
    }

    func play(_ animation: AnimationName) {
        creature?.play(animation, at: currentTime)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutCreature()
    }

    private func layoutCreature() {
        guard let creature, size.width > 0 else { return }
        let canvas = CGFloat(creature.spec.canvas)
        var scale = size.width * creatureWidthShare * presence / canvas
        // Also fit the height: on wide, short views (iPhone Duo, landscape) a width-based size would push
        // the head out of the top. Keep the tallest point (plus room for hops and wing flaps) inside the view.
        if let b = contentBounds, size.height > 0 {
            let top = canvas / 2 - b.minY                       // highest drawn point, node coords (y up)
            let above = max(1, top - creature.groundY) * 1.18   // feet to top, with animation headroom
            let room = size.height * (0.5 + groundShare) - size.height * 0.04
            scale = min(scale, room / above)
            let wide = max(1, b.width) * 1.1
            scale = min(scale, size.width * 0.96 / wide)
        }
        creature.setScale(scale)
        // Put the feet a little below the middle of the screen.
        creature.position.y = -size.height * groundShare - creature.groundY * scale
        creature.position.x = max(min(creature.position.x, size.width / 2), -size.width / 2)
    }

    override func update(_ time: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 0 : min(time - lastTime, 1.0 / 20))
        lastTime = time
        currentTime = time
        guard let creature else { return }
        creature.update(at: time)

        if strolls, creature.animator.current == .walk {
            // ~ one body length every 2.5 seconds, turning at the screen edges.
            let speed = size.width * 0.18
            creature.position.x += speed * creature.facing * dt
            let limit = size.width * 0.2
            if creature.position.x > limit { creature.facing = -1 }
            if creature.position.x < -limit { creature.facing = 1 }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tapToCheer, let creature, let touch = touches.first else { return }
        if creature.hitTest(touch.location(in: creature)) {
            creature.play(.happy, at: currentTime)
            onAnimationChange?(.happy)
        }
    }
}
