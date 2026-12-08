import SpriteKit

/// One animated Wanderkin built from its part images.
///
/// How it works: every part PNG is the full 1024×1024 canvas, already drawn where it
/// sits on the animal. Each part gets an invisible "pivot" node placed at its pivot
/// point (top of a leg, base of the tail, neck...). The image hangs inside that pivot
/// node, shifted so it still lines up with the other parts. Rotating the pivot node
/// then swings the part around the right spot, and children follow their parent
/// (ears ride on the head, the head and tail ride on the body).
final class CreatureNode: SKNode {
    let spec: CreatureSpec
    let rig: RigDefinition
    let animator: Animator

    /// Moves for hops; everything visible hangs under it.
    private let rigRoot = SKNode()
    private let shadow: SKShapeNode
    private var pivotNodes: [Part: SKNode] = [:]
    private var restPositions: [Part: CGPoint] = [:]
    private var pivotMarkers: [SKNode] = []
    private var sprites: [Part: SKSpriteNode] = [:]
    private var zzzTimer: TimeInterval = 0
    /// Canvas y (SpriteKit coords) where the paws touch the ground.
    let groundY: CGFloat

    /// 1 = facing right (as drawn), -1 = facing left.
    var facing: CGFloat = 1 { didSet { rigRoot.xScale = facing } }

    init(spec: CreatureSpec, rig: RigDefinition, textures: [Part: SKTexture]) {
        self.spec = spec
        self.rig = rig
        self.animator = Animator(rig: rig, metrics: spec.metrics)
        let half = spec.canvas / 2
        // Lowest leg pivot + leg length = where the feet are.
        let footCanvasY = rig.legs.compactMap { spec.pivot($0)?.y }.max().map { $0 + spec.legLength } ?? spec.canvas * 0.9
        groundY = CGFloat(half - footCanvasY)
        shadow = SKShapeNode(ellipseOf: CGSize(width: spec.canvas * 0.55, height: 46))
        super.init()

        shadow.fillColor = UIColor(white: 0, alpha: 0.12)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: groundY)
        shadow.zPosition = -10
        addChild(shadow)
        addChild(rigRoot)

        func toScene(_ p: (x: Double, y: Double)) -> CGPoint {
            CGPoint(x: p.x - half, y: half - p.y) // canvas (y down) -> SpriteKit (y up, centered)
        }

        for part in rig.buildOrder {
            guard let texture = textures[part] else { continue }
            // A part with no pivot of its own (eyes_closed) shares its parent's pivot.
            guard let pivot = spec.pivot(part) ?? rig.parent(of: part).flatMap({ spec.pivot($0) }) else { continue }
            let parentPart = rig.parent(of: part)
            let parentNode: SKNode = parentPart.flatMap { pivotNodes[$0] } ?? rigRoot
            let parentPivot = parentPart.flatMap { spec.pivot($0) }.map(toScene) ?? .zero

            let pivotNode = SKNode()
            let p = toScene(pivot)
            pivotNode.position = CGPoint(x: p.x - parentPivot.x, y: p.y - parentPivot.y)
            parentNode.addChild(pivotNode)
            pivotNodes[part] = pivotNode
            restPositions[part] = pivotNode.position

            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: spec.canvas, height: spec.canvas))
            sprite.position = CGPoint(x: -p.x, y: -p.y)
            // zPosition adds up through parents; pivot nodes stay at 0, so this is the draw order.
            sprite.zPosition = CGFloat(rig.drawOrder.firstIndex(of: part) ?? 0)
            pivotNode.addChild(sprite)
            sprites[part] = sprite

            let marker = SKShapeNode(circleOfRadius: 9)
            marker.fillColor = .systemRed
            marker.strokeColor = .white
            marker.lineWidth = 3
            marker.zPosition = 100
            marker.isHidden = true
            pivotNode.addChild(marker)
            pivotMarkers.append(marker)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Recolor the irises using the animal's eye mask (if its art has one): a faint tint on carriers
    /// ("a tell for sharp-eyed players"), ruby eyes on Cloud (albino).
    func tintEyes(morph: Morph?, carried: Carried?) {
        let tint: (UIColor, CGFloat)?
        switch (morph, carried) {
        case (.cloud, _): tint = (UIColor(red: 0.85, green: 0.25, blue: 0.35, alpha: 1), 0.75)
        case (nil, .shadow?): tint = (UIColor(red: 0.12, green: 0.1, blue: 0.2, alpha: 1), 0.35)
        case (nil, .cloud?): tint = (UIColor(red: 0.95, green: 0.95, blue: 1.0, alpha: 1), 0.4)
        default: tint = nil
        }
        guard let (color, alpha) = tint, let head = sprites[.head],
              let url = Bundle.main.url(forResource: "eyes_mask", withExtension: "png", subdirectory: "Creatures/\(spec.name)"),
              let mask = UIImage(contentsOfFile: url.path) else { return }
        let eyes = SKSpriteNode(texture: SKTexture(image: mask), size: head.size)
        eyes.color = color
        eyes.colorBlendFactor = 1
        eyes.alpha = alpha
        eyes.position = head.position
        eyes.zPosition = head.zPosition + 0.4 // above the head, below eyes_closed
        head.parent?.addChild(eyes)
    }

    /// Starlit Eclipse: sprinkle this animal's own star pattern over its body.
    func addStarFreckles(seed: UInt64, constellation: String?) {
        guard let body = sprites[.body], let image = CreatureLibrary.image(spec.name, part: .body),
              let mask = AlphaMask(image: image) else { return }
        let stars = StarFrecklesNode(stars: StarPattern.stars(seed: seed, constellation: constellation),
                                     mask: mask, canvas: CGFloat(spec.canvas))
        // Same space as the body sprite, drawn just above it (below the near legs and head).
        stars.position = body.position
        stars.zPosition = body.zPosition + 0.5
        body.parent?.addChild(stars)
    }

    var showsPivots = false { didSet { pivotMarkers.forEach { $0.isHidden = !showsPivots } } }

    func play(_ name: AnimationName, at time: TimeInterval) {
        animator.play(name, at: time)
    }

    /// Call once per frame from the scene.
    func update(at time: TimeInterval) {
        let pose = animator.pose(at: time)
        apply(pose)
        if animator.activeEffects.contains("zzz") {
            if time - zzzTimer > 1.3 { zzzTimer = time; spawnZ() }
        }
    }

    private func apply(_ pose: Pose) {
        for (part, node) in pivotNodes {
            let t = pose[part]
            let rest = restPositions[part] ?? .zero
            node.position = CGPoint(x: rest.x + CGFloat(t.dx), y: rest.y + CGFloat(t.dy))
            node.zRotation = CGFloat(t.angle * .pi / 180)
            node.xScale = CGFloat(t.sx)
            node.yScale = CGFloat(t.sy)
            node.alpha = CGFloat(t.alpha)
        }
        rigRoot.position = CGPoint(x: CGFloat(pose.root.dx), y: CGFloat(pose.root.dy))
        // Shadow shrinks and fades while the creature is in the air.
        let lift = CGFloat(max(0, pose.root.dy) / 200)
        shadow.setScale(1 - 0.35 * lift)
        shadow.alpha = 1 - 0.5 * lift
    }

    private func spawnZ() {
        guard let head = spec.pivot(.head) else { return }
        let half = spec.canvas / 2
        let headX = CGFloat(head.x - half + 140), headY = CGFloat(half - head.y + 120)
        let z = SKLabelNode(text: "z")
        z.fontName = "AvenirNext-Heavy"
        z.fontSize = 70
        z.fontColor = UIColor(red: 0.45, green: 0.5, blue: 0.75, alpha: 1)
        z.position = CGPoint(x: headX * facing, y: headY)
        z.zPosition = 50
        z.alpha = 0
        addChild(z)
        let drift = SKAction.group([
            .moveBy(x: 70 * facing, y: 160, duration: 2.2),
            .sequence([.fadeIn(withDuration: 0.4), .wait(forDuration: 1.1), .fadeOut(withDuration: 0.7)]),
            .scale(to: 1.5, duration: 2.2),
        ])
        z.run(.sequence([drift, .removeFromParent()]))
    }

    /// True if a point (in this node's coordinates) lands on the creature's body area.
    func hitTest(_ point: CGPoint) -> Bool {
        let size = CGFloat(spec.canvas * 0.7)
        return CGRect(x: -size / 2, y: groundY, width: size, height: size).contains(point)
    }
}
