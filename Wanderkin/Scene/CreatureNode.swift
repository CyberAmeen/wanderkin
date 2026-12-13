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
    /// A soft ground shadow, plus a darker contact patch right under the feet.
    private let shadow = SKSpriteNode(texture: CreatureNode.softDisc)
    private let contact = SKSpriteNode(texture: CreatureNode.softDisc)
    /// Where each part's full canvas sits (the overlays for eyes and star freckles use this).
    private var canvasOrigins: [Part: CGPoint] = [:]
    private var pivotNodes: [Part: SKNode] = [:]
    private var restPositions: [Part: CGPoint] = [:]
    private var pivotMarkers: [SKNode] = []
    private var sprites: [Part: SKSpriteNode] = [:]
    private var zzzTimer: TimeInterval = 0
    /// Canvas y (SpriteKit coords) where the paws touch the ground.
    let groundY: CGFloat
    /// Feet-to-top height of the drawn art as a fraction of the canvas (1 when the parts aren't cropped).
    private(set) var drawnHeightFraction: CGFloat = 1

    /// 1 = facing right (as drawn), -1 = facing left. Setting it flips at once; use `turn(to:)` to turn smoothly.
    var facing: CGFloat = 1 { didSet { if !turning { shownFacing = facing; rigRoot.xScale = facing } } }
    private var turning = false
    /// The facing actually drawn: slides through 0 during a turn, so the animal swivels instead of snapping.
    private var shownFacing: CGFloat = 1

    // Procedural life layered on top of the rig clips (squash and stretch, glances, lean).
    private var squash: CGFloat = 0
    private var squashVelocity: CGFloat = 0
    private var lean: CGFloat = 0
    private var lastRootDY: Double = 0
    private var lastTime: TimeInterval = 0
    private var gesture: (kind: Gesture, start: TimeInterval, sign: CGFloat)?
    private var pendingGesture: Gesture?

    /// Little idle behaviours on top of the loop, so animals don't all look like they're on a turntable.
    enum Gesture: CaseIterable {
        case look, sniff, stretch, perk
        var duration: TimeInterval {
            switch self { case .look: 2.4; case .sniff: 1.8; case .stretch: 1.7; case .perk: 1.1 }
        }
    }

    enum Emote {
        case heart, note, sparkle, sleepy
        /// Living den reactions: a grumpy huff, surprise, curiosity, a granted wish.
        case huff, wow, question, star
        var symbol: String {
            switch self {
            case .heart: "heart.fill"; case .note: "music.note"; case .sparkle: "sparkles"; case .sleepy: "moon.zzz.fill"
            case .huff: "cloud.fill"; case .wow: "exclamationmark"; case .question: "questionmark"; case .star: "star.fill"
            }
        }
        var color: UIColor {
            switch self {
            case .heart: UIColor(red: 1, green: 0.37, blue: 0.54, alpha: 1)
            case .note: UIColor(red: 0.56, green: 0.49, blue: 1, alpha: 1)
            case .sparkle: UIColor(red: 1, green: 0.73, blue: 0.22, alpha: 1)
            case .sleepy: UIColor(red: 0.42, green: 0.47, blue: 0.85, alpha: 1)
            case .huff: UIColor(red: 0.55, green: 0.58, blue: 0.66, alpha: 1)
            case .wow: UIColor(red: 1, green: 0.45, blue: 0.25, alpha: 1)
            case .question: UIColor(red: 0.24, green: 0.65, blue: 1, alpha: 1)
            case .star: UIColor(red: 1, green: 0.73, blue: 0.22, alpha: 1)
            }
        }
    }

    convenience init(spec: CreatureSpec, rig: RigDefinition, art: CreatureArt) {
        self.init(spec: spec, rig: rig, textures: art.textures, rects: art.rects)
    }

    init(spec: CreatureSpec, rig: RigDefinition, textures: [Part: SKTexture], rects: [Part: CGRect] = [:]) {
        self.spec = spec
        self.rig = rig
        self.animator = Animator(rig: rig, metrics: spec.metrics)
        let half = spec.canvas / 2
        // Lowest leg pivot + leg length = where the feet are.
        let footCanvasY = rig.legs.compactMap { spec.pivot($0)?.y }.max().map { $0 + spec.legLength } ?? spec.canvas * 0.9
        groundY = CGFloat(half - footCanvasY)
        super.init()
        if let top = rects.values.map(\.minY).min() {
            drawnHeightFraction = max(0.2, min(1, CGFloat(footCanvasY - Double(top)) / CGFloat(spec.canvas)))
        }

        shadow.size = CGSize(width: spec.canvas * 0.62, height: 84)
        shadow.position = CGPoint(x: 0, y: groundY)
        shadow.zPosition = -10
        contact.size = CGSize(width: spec.canvas * 0.42, height: 34)
        contact.position = CGPoint(x: 0, y: groundY + 2)
        contact.zPosition = -9
        for s in [shadow, contact] { s.color = .black; s.colorBlendFactor = 1 }
        setShadow(color: UIColor(white: 0, alpha: 1), strength: 0.5)
        addChild(shadow)
        addChild(contact)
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

            let origin = CGPoint(x: -p.x, y: -p.y)
            canvasOrigins[part] = origin
            let sprite: SKSpriteNode
            if let r = rects[part] {
                // A cropped part: sized to its crop and moved to where the crop sits on the canvas.
                sprite = SKSpriteNode(texture: texture, size: r.size)
                sprite.position = CGPoint(x: origin.x + r.midX - CGFloat(half), y: origin.y + CGFloat(half) - r.midY)
            } else {
                sprite = SKSpriteNode(texture: texture, size: CGSize(width: spec.canvas, height: spec.canvas))
                sprite.position = origin
            }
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
        let eyes = SKSpriteNode(texture: SKTexture(image: mask), size: CGSize(width: spec.canvas, height: spec.canvas))
        eyes.color = color
        eyes.colorBlendFactor = 1
        eyes.alpha = alpha
        eyes.position = canvasOrigins[.head] ?? head.position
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
        stars.position = canvasOrigins[.body] ?? body.position
        stars.zPosition = body.zPosition + 0.5
        body.parent?.addChild(stars)
    }

    var showsPivots = false { didSet { pivotMarkers.forEach { $0.isHidden = !showsPivots } } }

    func play(_ name: AnimationName, at time: TimeInterval) {
        let wasHopping = animator.current == .happy
        animator.play(name, at: time)
        // A little crouch before a hop (anticipation).
        if name == .happy && !wasHopping { bounce(-0.07) }
        if name == .sleep || name == .happy { gesture = nil }
    }

    /// Turn to face left (-1) or right (1) with a quick swivel instead of a mirror snap.
    func turn(to direction: CGFloat) {
        guard direction != facing else { return }
        turning = true
        facing = direction
        turning = false
    }

    /// Start a small idle behaviour (ignored while asleep or mid-hop).
    func perform(_ g: Gesture, at time: TimeInterval) {
        guard animator.current == .idle || animator.current == .walk else { return }
        gesture = (g, time, Bool.random() ? 1 : -1)
        if g == .stretch || g == .perk { bounce(g == .perk ? 0.05 : -0.04) }
    }

    /// Kick the squash-and-stretch spring: negative squashes (flatter), positive stretches (taller).
    func bounce(_ amount: CGFloat) {
        squashVelocity += amount * 26
    }

    /// Sit the animal in the scene's light: a multiply-style tint (white = no change).
    func setLighting(_ color: UIColor, amount: CGFloat) {
        for s in sprites.values {
            s.color = color
            s.colorBlendFactor = amount
        }
    }

    /// The ground shadow takes the ground's own colour (a dark green on grass, indigo at night), not grey.
    func setShadow(color: UIColor, strength: CGFloat) {
        shadow.color = color
        contact.color = color
        shadow.alpha = 0.32 * strength
        contact.alpha = 0.55 * strength
        shadowStrength = strength
    }
    private var shadowStrength: CGFloat = 0.5

    /// A speech-bubble emote that pops up over the head, floats and fades.
    func emote(_ e: Emote) {
        let bubble = SKSpriteNode(texture: Self.bubbleTexture(e))
        let size: CGFloat = 230
        bubble.size = CGSize(width: size, height: size * 1.12)
        let head = spec.pivot(.head).map { CGPoint(x: CGFloat($0.x - spec.canvas / 2), y: CGFloat(spec.canvas / 2 - $0.y)) } ?? .zero
        bubble.anchorPoint = CGPoint(x: 0.5, y: 0)
        bubble.position = CGPoint(x: head.x * facing + 40 * facing, y: head.y + 150)
        bubble.zPosition = 60
        bubble.setScale(0.01)
        addChild(bubble)
        let pop = SKAction.sequence([.scale(to: 1.18, duration: 0.14), .scale(to: 0.94, duration: 0.09), .scale(to: 1, duration: 0.07)])
        let float = SKAction.group([.moveBy(x: 0, y: 90, duration: 1.8), .sequence([.wait(forDuration: 1.3), .fadeOut(withDuration: 0.5)])])
        float.timingMode = .easeOut
        bubble.run(.sequence([pop, float, .removeFromParent()]))
    }

    /// Call once per frame from the scene.
    func update(at time: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 0 : min(time - lastTime, 1.0 / 20))
        lastTime = time
        let pose = animator.pose(at: time)
        apply(pose)
        applyLife(pose: pose, time: time, dt: dt)
        if animator.activeEffects.contains("zzz") {
            if time - zzzTimer > 1.3 { zzzTimer = time; spawnZ() }
        }
    }

    /// Everything the clips don't do: squash on landing, smooth turns, glances and sniffs, a forward lean on walks.
    private func applyLife(pose: Pose, time: TimeInterval, dt: CGFloat) {
        // Landing squash and take-off stretch, from the hop's own height curve.
        let dy = pose.root.dy
        if lastRootDY > 10 && dy <= 2 { bounce(-0.11) }
        if lastRootDY <= 2 && dy > 2 { bounce(0.06) }
        lastRootDY = dy

        // A springy squash value (stiff, lightly damped: one big wobble and a small one).
        if dt > 0 {
            let accel = -340 * squash - 15 * squashVelocity
            squashVelocity += accel * dt
            squash += squashVelocity * dt
        }

        // Turning: slide the drawn facing toward the real one (about 0.16s), squeezing through the middle.
        if dt > 0, shownFacing != facing {
            let step = dt / 0.08
            shownFacing = facing > shownFacing ? min(facing, shownFacing + step) : max(facing, shownFacing - step)
        }
        // Don't let the mirror pass through a paper-thin 0: hold at least 18% width.
        let turnX = shownFacing >= 0 ? max(0.18, shownFacing) : min(-0.18, shownFacing)

        // Gestures: smooth in, hold, smooth out.
        var headAngle: CGFloat = 0, tailAngle: CGFloat = 0, stretchX: CGFloat = 0, earAngle: CGFloat = 0
        if let g = gesture {
            let t = time - g.start
            if t >= g.kind.duration {
                gesture = nil
            } else {
                let d = g.kind.duration
                let env = CGFloat(Self.smooth(min(1, t / 0.3)) * Self.smooth(min(1, (d - t) / 0.35)))
                switch g.kind {
                case .look:
                    // Glance up-and-back, then the other way.
                    let phase = t < d / 2 ? g.sign : -g.sign
                    headAngle = (6 + 5 * phase) * env
                case .sniff:
                    // Nose to the ground, with quick little sniffs.
                    headAngle = (-16 + 3 * CGFloat(sin(t * 2 * .pi * 6))) * env
                    tailAngle = 10 * env
                case .stretch:
                    stretchX = 0.07 * env
                    headAngle = 9 * env
                    tailAngle = 18 * env
                case .perk:
                    headAngle = 7 * env
                    earAngle = 10 * env * CGFloat(sin(t * 2 * .pi * 3))
                }
            }
        }
        if let head = pivotNodes[.head] { head.zRotation += headAngle * .pi / 180 }
        if let tail = pivotNodes[.tail] { tail.zRotation += tailAngle * .pi / 180 }
        if let ears = pivotNodes[.ears] ?? pivotNodes[.crest] { ears.zRotation += earAngle * .pi / 180 }

        // Lean into a walk a touch.
        let wantLean: CGFloat = animator.current == .walk ? -2.2 : 0
        lean += (wantLean - lean) * min(1, dt * 6)

        let sy = 1 + squash - stretchX * 0.6
        let sx = 1 - squash * 0.7 + stretchX
        rigRoot.xScale = turnX * sx
        rigRoot.yScale = sy
        // Scale around the feet, not the canvas centre, so squashing never lifts the paws off the ground.
        rigRoot.position = CGPoint(x: CGFloat(pose.root.dx), y: CGFloat(pose.root.dy) + groundY * (1 - sy) + lift)
        rigRoot.zRotation = lean * facing * .pi / 180
    }

    private static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }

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
        // Shadow shrinks and fades while the creature is in the air; the contact patch goes first.
        let air = min(1.6, (CGFloat(max(0, pose.root.dy)) + self.lift) / 200)
        shadow.setScale(max(0.45, 1 - 0.35 * air))
        shadow.alpha = 0.32 * shadowStrength * max(0.25, 1 - 0.5 * air)
        contact.alpha = 0.55 * shadowStrength * max(0, 1 - 2.5 * air)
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

    // MARK: Living den

    /// Held up off the ground by the player (canvas pixels). The shadow stays on the grass and shrinks.
    var lift: CGFloat = 0

    /// Which part of the animal a point (in this node's coordinates) is on, for sweet-spot petting.
    func petRegion(at point: CGPoint) -> SweetSpot {
        let half = spec.canvas / 2
        func conv(_ p: (x: Double, y: Double)) -> CGPoint { CGPoint(x: p.x - half, y: half - p.y) }
        // Undo the facing flip so "front" is always +x, and undo the lift.
        let p = CGPoint(x: point.x * facing, y: point.y - lift)
        let head = spec.pivot(.head).map(conv) ?? CGPoint(x: 0, y: -100)
        let tail = spec.pivot(.tail).map(conv) ?? CGPoint(x: -230, y: -70)
        if p.x > head.x - 40 { return p.y > head.y + 170 ? .head : .chin }
        if p.x < tail.x + 60 { return .tail }
        return .back
    }

    /// A small heart that floats up from a point (in this node's coordinates) while petting.
    func floatHeart(at point: CGPoint, big: Bool = false) {
        let heart = SKSpriteNode(texture: Self.heartTexture)
        let size: CGFloat = big ? 120 : 80
        heart.size = CGSize(width: size, height: size)
        heart.position = point
        heart.zPosition = 70
        heart.setScale(0.2)
        heart.zRotation = .random(in: -0.4...0.4)
        addChild(heart)
        let drift = CGFloat.random(in: -60...60)
        let rise = SKAction.group([.moveBy(x: drift, y: 220, duration: 1.1), .sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.5)])])
        rise.timingMode = .easeOut
        heart.run(.sequence([.scale(to: 1, duration: 0.12), rise, .removeFromParent()]))
    }

    static let heartTexture: SKTexture = {
        let config = UIImage.SymbolConfiguration(pointSize: 60, weight: .black)
        let img = UIImage(systemName: "heart.fill", withConfiguration: config)?
            .withTintColor(UIColor(red: 1, green: 0.37, blue: 0.54, alpha: 1), renderingMode: .alwaysOriginal) ?? UIImage()
        return SKTexture(image: img)
    }()

    /// True if a point (in this node's coordinates) lands on the creature's body area.
    func hitTest(_ point: CGPoint) -> Bool {
        let size = CGFloat(spec.canvas * 0.7)
        return CGRect(x: -size / 2, y: groundY + lift, width: size, height: size).contains(point)
    }

    // MARK: Shared textures

    /// A white disc that fades out at the edge (for soft shadows).
    static let softDisc: SKTexture = {
        let size = CGSize(width: 128, height: 128)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.55).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) else { return }
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 64, y: 64), startRadius: 0,
                                             endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        }
        return SKTexture(image: img)
    }()

    private static var bubbles: [String: SKTexture] = [:]

    /// A cream speech bubble with an ink outline and the emote's symbol, drawn once per emote.
    static func bubbleTexture(_ e: Emote) -> SKTexture {
        if let t = bubbles[e.symbol] { return t }
        let w: CGFloat = 120, h: CGFloat = 134
        let ink = UIColor(red: 0.23, green: 0.16, blue: 0.12, alpha: 1)
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { ctx in
            let c = ctx.cgContext
            let circle = CGRect(x: 8, y: 6, width: w - 16, height: w - 16)
            let path = UIBezierPath(ovalIn: circle)
            // Little tail pointing down to the animal.
            let tail = UIBezierPath()
            tail.move(to: CGPoint(x: w / 2 - 14, y: circle.maxY - 8))
            tail.addLine(to: CGPoint(x: w / 2, y: h - 4))
            tail.addLine(to: CGPoint(x: w / 2 + 14, y: circle.maxY - 8))
            tail.close()
            // Drop edge (a darker copy just below), like the app's cards.
            c.saveGState()
            c.translateBy(x: 0, y: 4)
            ink.withAlphaComponent(0.35).setFill(); path.fill(); tail.fill()
            c.restoreGState()
            ink.setStroke()
            UIColor(red: 1, green: 0.99, blue: 0.97, alpha: 1).setFill()
            for p in [path, tail] { p.lineWidth = 7; p.stroke() }
            path.fill(); tail.fill()
            let config = UIImage.SymbolConfiguration(pointSize: 50, weight: .black)
            if let sym = UIImage(systemName: e.symbol, withConfiguration: config)?.withTintColor(e.color, renderingMode: .alwaysOriginal) {
                let r = CGRect(x: circle.midX - sym.size.width / 2, y: circle.midY - sym.size.height / 2,
                               width: sym.size.width, height: sym.size.height)
                sym.draw(in: r)
            }
        }
        let t = SKTexture(image: img)
        bubbles[e.symbol] = t
        return t
    }
}
