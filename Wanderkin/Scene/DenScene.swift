import SpriteKit
import UIKit

/// The den: a glade with a hollow-tree home, where your Wanderkin roam the meadow, play and nap,
/// and your eggs wait in a nest by the door. The sky follows the real time of day.
///
/// Art (Resources/Den, made by art/den/v2/den_svg.py) is four layers on one 2160×2340 canvas:
/// den_sky_<time>, den_clouds_<time>, den_back_<time> (hills, tree, meadow) and den_front_<time>
/// (big grass drawn over the animals). A phone shows the middle 1080 columns; wider screens see more.
final class DenScene: SKScene {
    private struct Resident {
        let kinID: UUID
        let node: CreatureNode
        var depth: CGFloat
        var target: (x: CGFloat, depth: CGFloat)?
        var nextDecision: TimeInterval = 0
        /// A short daytime nap ends at this time.
        var napUntil: TimeInterval?
        /// Walking over to say hi to this friend.
        var visiting: UUID?
        /// Rarity size boost (mythics stand bigger).
        var presence: CGFloat = 1
        /// On a short flight (bird rig) to `target`.
        var flying = false
        /// Temperament, quirk and likes (living den).
        var personality: Personality?
        var species: String = ""
        /// In the player's hand, or flying through the air after a toss.
        var held = false
        var airborne = false
        /// Sitting, eating or another short activity ends at this time.
        var activityUntil: TimeInterval?
    }

    // MARK: Canvas geometry (art pixels, y down from the top of the 2160×2340 canvas)

    private enum Canvas {
        static let size = CGSize(width: 2160, height: 2340)
        /// The meadow band the animals walk in: back row (by the door) to front row.
        static let backY: CGFloat = 1215
        static let frontY: CGFloat = 1990
        static let minX: CGFloat = 220
        static let maxX: CGFloat = 1940
        /// The pond (animals don't stand in it).
        static let pond = CGRect(x: 1440 - 300, y: 1552 - 120, width: 600, height: 230)
        static let nest = CGPoint(x: 1290, y: 1245)
        static let window = CGPoint(x: 1055, y: 923)
        static let lantern = CGPoint(x: 1198, y: 966)
        /// Width of a front-row animal's 1024px rig canvas, in den canvas pixels (the animal fills ~60% of it).
        static let creatureWidth: CGFloat = 500
        /// Width of a front-row decor item's 256px image, in den canvas pixels.
        static let decorWidth: CGFloat = 360
    }

    private var residents: [Resident] = []
    private var decorNodes: [UUID: SKNode] = [:]
    private let skyNode = SKSpriteNode()
    private let cloudsNode = SKSpriteNode()
    private let backNode = SKSpriteNode()
    private let frontNode = SKSpriteNode()
    private let nestNode = SKNode()
    private let ambientNode = SKNode()
    private let glowNode = SKNode()
    /// The real moon, in tonight's phase (sky events, behind the `skyEvents` flag).
    private let moonNode = SKSpriteNode()
    var showsMoon = false { didSet { if showsMoon != oldValue { layoutMoon() } } }
    private var timeOfDay: TimeOfDay = .day
    private var loadedTime: TimeOfDay?
    private var lastTime: TimeInterval = 0
    private var currentTime: TimeInterval = 0
    private var eggKinds: [Egg.Kind] = []
    /// Most animals shown at once (each one is 9 textures).
    static let maxResidents = 8

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = UIColor(red: 0.62, green: 0.83, blue: 0.93, alpha: 1)
        skyNode.zPosition = -300
        cloudsNode.zPosition = -290
        moonNode.zPosition = -295
        backNode.zPosition = -200
        glowNode.zPosition = -150
        nestNode.zPosition = 5
        frontNode.zPosition = 1000
        ambientNode.zPosition = 1100
        for n in [skyNode, cloudsNode, backNode, frontNode] { n.anchorPoint = CGPoint(x: 0.5, y: 0) }
        [skyNode, moonNode, cloudsNode, backNode, glowNode, nestNode, frontNode, ambientNode].forEach(addChild)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        setTime(DemoMode.timeOfDay(Date()))
    }

    // MARK: Layout

    /// Art scale: the canvas covers the whole view, bottom-aligned (wide screens crop the sky, not the meadow).
    private var artScale: CGFloat {
        max(size.width / Canvas.size.width, size.height / Canvas.size.height)
    }

    /// Canvas pixel (y down) → scene point.
    private func point(_ c: CGPoint) -> CGPoint {
        CGPoint(x: (c.x - Canvas.size.width / 2) * artScale, y: -size.height / 2 + (Canvas.size.height - c.y) * artScale)
    }

    private func canvasY(_ depth: CGFloat) -> CGFloat { Canvas.backY + depth * (Canvas.frontY - Canvas.backY) }
    private func laneY(_ depth: CGFloat) -> CGFloat { point(CGPoint(x: 0, y: canvasY(depth))).y }
    /// Back of the meadow is further away, so smaller.
    private func depthScale(_ depth: CGFloat) -> CGFloat { 0.58 + 0.42 * depth }

    /// The part of the meadow that is on screen, in scene x.
    private var walkRange: ClosedRange<CGFloat> {
        let half = size.width / 2 - size.width * 0.1
        let lo = max(point(CGPoint(x: Canvas.minX, y: 0)).x, -half)
        let hi = min(point(CGPoint(x: Canvas.maxX, y: 0)).x, half)
        return lo...max(lo + 1, hi)
    }

    private func inPond(x: CGFloat, depth: CGFloat) -> Bool {
        let cx = x / artScale + Canvas.size.width / 2
        return Canvas.pond.contains(CGPoint(x: cx, y: canvasY(depth)))
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size.width > 0 else { return }
        layoutArt()
        layoutMoon()
        for r in residents { place(r) }
        layoutDecor()
        layoutNest()
        startAmbient()
    }

    private func layoutArt() {
        let w = Canvas.size.width * artScale, h = Canvas.size.height * artScale
        let bottom = CGPoint(x: 0, y: -size.height / 2)
        for n in [skyNode, backNode, frontNode] {
            n.size = CGSize(width: w, height: h)
            n.position = bottom
        }
        cloudsNode.size = CGSize(width: w, height: h)
        cloudsNode.removeAllActions()
        cloudsNode.position = bottom
        // Clouds drift slowly back and forth.
        let drift = 70 * artScale
        let moves: [SKAction] = [.moveBy(x: drift, y: 0, duration: 38), .moveBy(x: -2 * drift, y: 0, duration: 76),
                                 .moveBy(x: drift, y: 0, duration: 38)]
        moves.forEach { $0.timingMode = .easeInEaseOut }
        cloudsNode.run(.repeatForever(.sequence(moves)))
    }

    // MARK: Contents

    /// Show these Wanderkin (first `maxResidents`), decor, and eggs in the nest. Keeps animals already here.
    func update(kin: [Wanderkin], decor: [PlacedDecor], eggs: [Egg.Kind] = []) {
        let wanted = Array(kin.prefix(Self.maxResidents))
        let wantedIDs = Set(wanted.map(\.id))
        residents.filter { !wantedIDs.contains($0.kinID) }.forEach { $0.node.removeFromParent() }
        residents.removeAll { !wantedIDs.contains($0.kinID) }
        for (i, k) in wanted.enumerated() where !residents.contains(where: { $0.kinID == k.id }) {
            guard let art = CreatureLibrary.artSpecies(for: k.species),
                  let spec = try? CreatureLibrary.loadSpec(art),
                  let rig = try? CreatureLibrary.loadRig(spec.rig),
                  // Cropped parts at 768px per canvas: sharp at front-row size on a 3x screen, light on memory.
                  let parts = try? CreatureLibrary.croppedTextures(for: spec, rig: rig, morph: k.morph,
                                                                   coat: CreatureLibrary.usableCoat(k.coat, species: k.species, art: art),
                                                                   maxPixels: 768) else { continue }
            let node = CreatureNode(spec: spec, rig: rig, art: parts)
            if k.morph == .starlit { node.addStarFreckles(seed: k.starSeed ?? 1, constellation: k.constellation) }
            node.tintEyes(morph: k.morph, carried: k.carried)
            // Spread out over the meadow; the buddy (first) stands near the front.
            // Start spread out over fixed spots (the buddy front and centre), with a little jitter, so a
            // full den never opens as one big clump.
            let slot = Self.startSlots[i % Self.startSlots.count]
            let range = walkRange
            var x = range.lowerBound + (range.upperBound - range.lowerBound) * (slot.x + .random(in: -0.04...0.04))
            var depth = min(1, max(0.05, slot.depth + .random(in: -0.05...0.05)))
            if let spot = k.restSpot {
                // Where the player last left it.
                x = range.lowerBound + (range.upperBound - range.lowerBound) * CGFloat(spot.x)
                depth = CGFloat(spot.depth)
            }
            for _ in 0..<8 where inPond(x: x, depth: depth) { x = .random(in: walkRange); depth = .random(in: 0.1...0.95) }
            node.position.x = x
            node.facing = Bool.random() ? 1 : -1
            addChild(node)
            var r = Resident(kinID: k.id, node: node, depth: depth, nextDecision: currentTime + .random(in: 0.5...3),
                             presence: CreatureLibrary.presence(for: k.species))
            r.personality = k.personality
            r.species = k.species
            residents.append(r)
            place(r)
            shade(r)
            node.play(timeOfDay.isSleepy ? .sleep : .idle, at: currentTime)
        }

        for k in wanted { if let j = residents.firstIndex(where: { $0.kinID == k.id }) { residents[j].personality = k.personality } }
        let wantedDecor = Set(decor.map(\.id))
        for (id, node) in decorNodes where !wantedDecor.contains(id) { node.removeFromParent(); decorNodes[id] = nil }
        for d in decor {
            let node = decorNodes[d.id] ?? makeDecorNode(d.item)
            if decorNodes[d.id] == nil { addChild(node); decorNodes[d.id] = node }
            node.userData = ["x": d.x, "depth": d.depth, "item": d.item]
        }
        layoutDecor()

        if eggs != eggKinds { eggKinds = eggs; layoutNest() }
    }

    /// Where residents start, as (share of the walkable width, depth): buddy first, then alternating sides and rows.
    private static let startSlots: [(x: CGFloat, depth: CGFloat)] = [
        (0.5, 0.88), (0.12, 0.55), (0.86, 0.3), (0.3, 0.12), (0.72, 0.7), (0.06, 0.95), (0.5, 0.35), (0.94, 0.92),
    ]

    private func place(_ r: Resident) {
        let s = self.scale(r, depth: r.depth)
        r.node.setScale(s)
        r.node.position.y = laneY(r.depth) - r.node.groundY * s
        // Held and tossed animals draw over everything, even the front grass.
        r.node.zPosition = r.held || r.airborne ? 1050 : 10 + r.depth * 800
        light(r)
    }

    /// Size by the art's width, but never so tall that a short, wide view (iPhone Duo) cuts heads off:
    /// the drawn animal (feet to ear tips, plus headroom) stays under 40% of the view height.
    /// Presence (mythics stand bigger) is kept, held or not.
    private func scale(_ r: Resident, depth: CGFloat) -> CGFloat {
        let byWidth = Canvas.creatureWidth * artScale
        let byHeight = size.height * 0.4 / (r.node.drawnHeightFraction * 1.18)
        return min(byWidth, byHeight) * r.presence / CGFloat(r.node.spec.canvas) * depthScale(depth)
    }

    /// Scene y on the grass → meadow depth (0 back row, 1 front row), unclamped.
    private func depth(atSceneY y: CGFloat) -> CGFloat {
        let canvasY = Canvas.size.height - (y + size.height / 2) / artScale
        return (canvasY - Canvas.backY) / (Canvas.frontY - Canvas.backY)
    }

    /// x as a share of the walkable meadow (how rest spots are saved).
    private func walkShare(_ x: CGFloat) -> Double {
        let r = walkRange
        return Double((x - r.lowerBound) / max(1, r.upperBound - r.lowerBound))
    }

    // MARK: Light

    /// Each time of day tints the animals like the art around them (multiply-style), and animals further
    /// back pick up a little of the sky's haze, so they sit in the scene instead of on top of it.
    private func light(_ r: Resident) {
        let haze = (1 - r.depth) * 0.5
        let tint: UIColor
        switch timeOfDay {
        case .dawn: tint = Self.mix(UIColor(red: 1, green: 0.9, blue: 0.9, alpha: 1), Self.hazeDay, haze)
        case .day: tint = Self.mix(UIColor(red: 1, green: 0.99, blue: 0.95, alpha: 1), Self.hazeDay, haze)
        case .sunset: tint = Self.mix(UIColor(red: 1, green: 0.86, blue: 0.74, alpha: 1), UIColor(red: 0.95, green: 0.8, blue: 0.82, alpha: 1), haze)
        case .night: tint = Self.mix(UIColor(red: 0.6, green: 0.63, blue: 0.9, alpha: 1), UIColor(red: 0.5, green: 0.53, blue: 0.82, alpha: 1), haze)
        }
        r.node.setLighting(tint, amount: 1)
    }

    private static let hazeDay = UIColor(red: 0.9, green: 0.95, blue: 1, alpha: 1)

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var (ar, ag, ab, aa): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (br, bg, bb, ba): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar + (br - ar) * t, green: ag + (bg - ag) * t, blue: ab + (bb - ab) * t, alpha: 1)
    }

    /// Shadows take the ground's colour: deep meadow green by day, indigo at night.
    private func shade(_ r: Resident) {
        switch timeOfDay {
        case .night: r.node.setShadow(color: UIColor(red: 0.02, green: 0.03, blue: 0.12, alpha: 1), strength: 0.9)
        case .sunset: r.node.setShadow(color: UIColor(red: 0.22, green: 0.12, blue: 0.16, alpha: 1), strength: 0.75)
        default: r.node.setShadow(color: UIColor(red: 0.12, green: 0.24, blue: 0.1, alpha: 1), strength: 0.7)
        }
    }

    private func layoutDecor() {
        for node in decorNodes.values {
            let x = (node.userData?["x"] as? Double) ?? 0.5
            let depth = CGFloat((node.userData?["depth"] as? Double) ?? 0.45)
            tintDecor(node)
            node.position = CGPoint(x: (CGFloat(x) - 0.5) * size.width * 0.9, y: laneY(depth))
            // Decor art is 256px with the item standing on the bottom edge.
            node.setScale(depthScale(depth) * Canvas.decorWidth * artScale / 256)
            node.zPosition = 10 + depth * 800 - 1
        }
    }

    /// Eggs you're incubating sit in the nest by the den door.
    private func layoutNest() {
        nestNode.removeAllChildren()
        guard !eggKinds.isEmpty else { return }
        let base = point(Canvas.nest)
        let eggW = 120 * artScale
        let shown = Array(eggKinds.prefix(3))
        for (i, kind) in shown.enumerated() {
            guard let url = Bundle.main.url(forResource: EggArt.fileName(kind), withExtension: "png", subdirectory: "Eggs"),
                  let img = UIImage(contentsOfFile: url.path) else { continue }
            let egg = SKSpriteNode(texture: SKTexture(image: img))
            // Egg art is 512² with the egg's base about 100px above the bottom edge.
            egg.anchorPoint = CGPoint(x: 0.5, y: 100.0 / 512)
            egg.setScale(eggW / 226)
            let spread = CGFloat(i) - CGFloat(shown.count - 1) / 2
            egg.position = CGPoint(x: base.x + spread * eggW * 0.62, y: base.y + abs(spread) * 6 * artScale)
            egg.zPosition = CGFloat(i == 1 ? 0 : 1)
            // A gentle wobble, out of step with each other.
            let wobble = SKAction.sequence([.rotate(toAngle: 0.06, duration: 0.18), .rotate(toAngle: -0.06, duration: 0.18),
                                            .rotate(toAngle: 0, duration: 0.12), .wait(forDuration: Double.random(in: 3...6))])
            egg.run(.sequence([.wait(forDuration: Double(i) * 1.3), .repeatForever(wobble)]))
            nestNode.addChild(egg)
        }
        // A woven rim in front of the eggs.
        let rim = SKShapeNode(ellipseOf: CGSize(width: 200 * artScale, height: 44 * artScale))
        rim.fillColor = UIColor(red: 0.71, green: 0.52, blue: 0.33, alpha: 1)
        rim.strokeColor = UIColor(red: 0.36, green: 0.24, blue: 0.14, alpha: 1)
        rim.lineWidth = max(2, 8 * artScale)
        rim.position = CGPoint(x: base.x, y: base.y - 4 * artScale)
        rim.zPosition = 2
        nestNode.addChild(rim)
    }

    private func makeDecorNode(_ item: String) -> SKNode {
        if let url = Bundle.main.url(forResource: "decor_\(item)", withExtension: "png", subdirectory: "Den"),
           let img = UIImage(contentsOfFile: url.path) {
            let sprite = SKSpriteNode(texture: SKTexture(image: img))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            return sprite
        }
        let label = SKLabelNode(text: "🎁")
        label.fontSize = 170
        label.verticalAlignmentMode = .bottom
        return label
    }

    /// At night decor is multiplied toward indigo so it sits in the night palette.
    private static let nightDecorTint = UIColor(red: 0.42, green: 0.45, blue: 0.75, alpha: 1)

    private func tintDecor(_ node: SKNode) {
        guard let sprite = node as? SKSpriteNode else { return }
        sprite.color = Self.nightDecorTint
        sprite.colorBlendFactor = timeOfDay == .night ? 1 : 0
    }

    /// Night only: drawn right over the crescent painted in den_sky_night (centre ~1521,329 on the canvas,
    /// ~225 across), so the sky shows the real phase instead.
    private func layoutMoon() {
        // Around new moon there's nothing to see (an outline ring read as a glitch).
        guard showsMoon, timeOfDay == .night, size.width > 0, SkyCalendar.moonIllumination(at: Date()) > 0.06 else {
            moonNode.isHidden = true; return
        }
        let d = 250 * artScale
        let img = MoonArt.image(phase: SkyCalendar.moonPhase(at: Date()), diameter: (d * 2).rounded())
        moonNode.texture = SKTexture(image: img)
        moonNode.size = CGSize(width: img.size.width / 2, height: img.size.height / 2)
        moonNode.position = point(CGPoint(x: 1521, y: 329))
        moonNode.isHidden = false
    }

    // MARK: Time of day

    func setTime(_ t: TimeOfDay) {
        let wasSleepy = timeOfDay.isSleepy
        timeOfDay = t
        if loadedTime != t {
            loadedTime = t
            func tex(_ layer: String) -> SKTexture? {
                guard let url = Bundle.main.url(forResource: "den_\(layer)_\(t.rawValue)", withExtension: "png", subdirectory: "Den"),
                      let img = UIImage(contentsOfFile: url.path) else { return nil }
                return SKTexture(image: img)
            }
            skyNode.texture = tex("sky")
            cloudsNode.texture = tex("clouds")
            backNode.texture = tex("back")
            frontNode.texture = tex("front")
            backgroundColor = t == .night ? UIColor(red: 0.05, green: 0.06, blue: 0.19, alpha: 1)
                                          : UIColor(red: 0.62, green: 0.83, blue: 0.93, alpha: 1)
            layoutArt()
            layoutMoon()
            decorNodes.values.forEach(tintDecor)
            startAmbient()
        }
        if t.isSleepy != wasSleepy {
            for r in residents { r.node.play(t.isSleepy ? .sleep : .idle, at: currentTime) }
        }
        for r in residents { light(r); shade(r) }
    }

    // MARK: Ambient life

    private static let dot: SKTexture = {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        return SKTexture(image: img)
    }()

    /// Fireflies and a glowing window at night; drifting pollen by day.
    private func startAmbient() {
        ambientNode.removeAllChildren()
        glowNode.removeAllChildren()
        guard size.width > 0 else { return }
        let night = timeOfDay == .night
        let evening = night || timeOfDay == .sunset

        if evening {
            for (c, r) in [(Canvas.window, 70.0), (Canvas.lantern, 58.0)] {
                let g = SKShapeNode(circleOfRadius: CGFloat(r) * artScale)
                g.fillColor = UIColor(red: 1, green: 0.83, blue: 0.42, alpha: night ? 0.3 : 0.18)
                g.strokeColor = .clear
                g.glowWidth = 10 * artScale
                g.position = point(c)
                g.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 1.6), .fadeAlpha(to: 1, duration: 1.6)])))
                glowNode.addChild(g)
            }
        }

        let count = night ? 16 : 14
        let top = point(CGPoint(x: 0, y: Canvas.backY - 260)).y
        let bottom = laneY(1)
        for _ in 0..<count {
            let mote = SKSpriteNode(texture: Self.dot)
            let r = night ? CGFloat.random(in: 3...5) : CGFloat.random(in: 2.5...4.5)
            mote.size = CGSize(width: r, height: r)
            mote.color = night ? UIColor(red: 1, green: 0.88, blue: 0.45, alpha: 1) : UIColor(red: 1, green: 0.98, blue: 0.88, alpha: 1)
            mote.colorBlendFactor = 1
            mote.alpha = 0
            mote.position = CGPoint(x: .random(in: -size.width / 2...size.width / 2), y: .random(in: bottom...top))
            if night {
                // Fireflies: a soft halo, wandering and blinking.
                let halo = SKSpriteNode(texture: Self.dot)
                halo.size = CGSize(width: r * 4, height: r * 4)
                halo.color = mote.color; halo.colorBlendFactor = 1; halo.alpha = 0.3
                mote.addChild(halo)
            }
            ambientNode.addChild(mote)
            let wander = SKAction.customAction(withDuration: 0) { node, _ in
                let dx = CGFloat.random(in: -40...40), dy = CGFloat.random(in: night ? -30...30 : 10...50)
                node.run(.moveBy(x: dx, y: dy, duration: .random(in: 2.5...4.5)))
            }
            let blink = SKAction.sequence([.fadeAlpha(to: night ? 1 : 0.8, duration: .random(in: 0.8...1.6)),
                                           .wait(forDuration: .random(in: 0.5...2)),
                                           .fadeAlpha(to: 0, duration: .random(in: 0.8...1.6))])
            let reset = SKAction.customAction(withDuration: 0) { [weak self] node, _ in
                guard let self else { return }
                node.position = CGPoint(x: .random(in: -self.size.width / 2...self.size.width / 2), y: .random(in: bottom...top))
            }
            mote.run(.sequence([.wait(forDuration: .random(in: 0...4)),
                                .repeatForever(.sequence([reset, wander, blink, .wait(forDuration: .random(in: 0...2))]))]))
        }
    }

    // MARK: Life

    override func update(_ time: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 0 : min(time - lastTime, 1.0 / 20))
        lastTime = time
        currentTime = time
        if Int(time) % 30 == 0 { setTime(DemoMode.timeOfDay(Date())) }
        checkLongPress(at: time)

        for i in residents.indices {
            var r = residents[i]
            r.node.update(at: time)
            defer { residents[i] = r }
            if r.held || r.airborne { continue }
            if timeOfDay.isSleepy { continue }
            if let until = r.activityUntil {
                guard time >= until else { continue }
                r.activityUntil = nil
                r.node.play(.idle, at: time)
                r.nextDecision = max(r.nextDecision, time + 1.5)
                continue
            }
            if let nap = r.napUntil {
                guard time >= nap else { continue }
                // Wake up with a big stretch.
                r.napUntil = nil
                r.node.play(.idle, at: time)
                r.node.perform(.stretch, at: time)
                r.nextDecision = time + 2.5
                continue
            }
            if let target = r.target {
                // Walk across the meadow: depth changes slower than x, as if seen from above.
                let speed = Canvas.creatureWidth * artScale * 0.22 * depthScale(r.depth)
                let dx = target.x - r.node.position.x
                let dDepth = target.depth - r.depth
                let screenDY = dDepth * (Canvas.frontY - Canvas.backY) * artScale
                let dist = hypot(dx, screenDY)
                if dist < 3 {
                    r.target = nil
                    if r.flying {
                        // Arrived mid-air: keep flapping until the flight clip lands on its own.
                        r.flying = false
                        r.nextDecision = max(r.nextDecision, time + 1)
                        continue
                    }
                    r.node.play(.idle, at: time)
                    r.node.bounce(-0.05) // settle on arrival
                    r.nextDecision = time + Double.random(in: 1.5...4)
                    if let friendID = r.visiting { r.visiting = nil; residents[i] = r; greet(i, friendID, at: time); r = residents[i] }
                } else {
                    let step = min(1, speed * (r.flying ? 1.6 : 1) * dt / dist)
                    if abs(dx) > 6 { r.node.turn(to: dx > 0 ? 1 : -1) }
                    r.node.position.x += dx * step
                    r.depth += dDepth * step
                    place(r)
                }
            } else if time >= r.nextDecision, r.node.animator.current != .happy, r.node.animator.current != .fly {
                decide(&r, index: i, at: time)
            }
        }
    }

    /// What an idle animal does next. Mostly small things in place (that's what makes them feel alive),
    /// sometimes a wander, a visit to a friend, a hop, or a short nap in the sun.
    private func decide(_ r: inout Resident, index i: Int, at time: TimeInterval) {
        // Winged ones (bird rig) sometimes take a short flight to a new spot and land there (Amin).
        if r.node.animator.rig.clip(.fly) != nil, Double.random(in: 0...1) < 0.18 {
            var x = CGFloat.random(in: walkRange), d = CGFloat.random(in: 0.05...1)
            for _ in 0..<8 where inPond(x: x, depth: d) { x = .random(in: walkRange); d = .random(in: 0.05...1) }
            r.target = (x, d)
            r.flying = true
            r.node.play(.fly, at: time)
            r.nextDecision = time + 4.8
            return
        }
        // What it does is weighted by temperament (design doc: Personality): sleepy ones nap more,
        // playful ones hop and play, shy ones hide behind decor, show-offs pose.
        let w = DenBehaviour.weights(r.personality?.temperament)
        let choices: [(Double, Int)] = [(w.wander, 0), (w.gesture, 1), (w.visit, 2), (w.play, 3), (w.nap * 0.6, 4),
                                        (w.hide, 5), (w.pose, 6)]
        var pick = Double.random(in: 0..<choices.reduce(0) { $0 + $1.0 })
        var choice = 0
        for (weight, c) in choices { if pick < weight { choice = c; break }; pick -= weight }
        switch choice {
        case 0:
            var x = CGFloat.random(in: walkRange), d = CGFloat.random(in: 0.05...1)
            for _ in 0..<8 where inPond(x: x, depth: d) { x = .random(in: walkRange); d = .random(in: 0.05...1) }
            r.target = (x, d)
            r.node.bounce(-0.04)
            r.node.play(.walk, at: time)
        case 1:
            let g: CreatureNode.Gesture = [.look, .look, .sniff, .sniff, .stretch, .perk].randomElement()!
            r.node.perform(g, at: time)
            if g == .perk { r.node.turn(to: -r.node.facing) }
            r.nextDecision = time + g.duration + .random(in: 0.5...2.5)
        case 2:
            // Go say hi to someone who's standing around.
            let others = residents.indices.filter { $0 != i && residents[$0].target == nil && residents[$0].napUntil == nil
                && !residents[$0].held && !residents[$0].airborne }
            if let j = others.randomElement() {
                let friend = residents[j]
                let side: CGFloat = r.node.position.x < friend.node.position.x ? -1 : 1
                let gap = Canvas.creatureWidth * artScale * 0.5 * depthScale(friend.depth)
                let x = min(walkRange.upperBound, max(walkRange.lowerBound, friend.node.position.x + side * gap))
                r.target = (x, friend.depth)
                r.visiting = friend.kinID
                residents[j].nextDecision = time + 30 // wait for the visitor
                r.node.play(.walk, at: time)
            } else {
                r.node.play(.happy, at: time)
                r.nextDecision = time + 3
            }
        case 3:
            r.node.play(.happy, at: time)
            if Bool.random() { r.node.emote(Bool.random() ? .note : .sparkle) }
            if r.personality?.quirk == .chasesTail || r.personality?.quirk == .victorySpin {
                // Spins round and round after the hop.
                let node = r.node
                let flip = SKAction.run { node.turn(to: -node.facing) }
                node.run(.sequence([.wait(forDuration: 1.8), flip, .wait(forDuration: 0.2), flip, .wait(forDuration: 0.2), flip,
                                    .wait(forDuration: 0.2), flip]))
                r.nextDecision = time + 3.2
            } else {
                r.nextDecision = time + 3
            }
        case 4:
            // A sunny nap (only by day; at night everyone sleeps anyway).
            r.node.play(.sleep, at: time)
            r.napUntil = time + .random(in: 8...16)
        case 5:
            // Shy ones tuck in just behind a decor item and peek out.
            if let spot = decorNodes.values.compactMap({ n -> (CGFloat, CGFloat)? in
                guard let d = n.userData?["depth"] as? Double, d > 0.12 else { return nil }
                return (n.position.x + CGFloat.random(in: -20...20), CGFloat(d) - 0.1)
            }).randomElement(), !inPond(x: spot.0, depth: spot.1) {
                r.target = (min(walkRange.upperBound, max(walkRange.lowerBound, spot.0)), max(0, spot.1))
                r.node.play(.walk, at: time)
            } else {
                r.node.perform(.look, at: time)
                r.nextDecision = time + CreatureNode.Gesture.look.duration + 1
            }
        default:
            // Pose: face the camera side of the meadow and show off.
            r.node.turn(to: r.node.position.x < 0 ? 1 : -1)
            r.node.perform(.perk, at: time)
            r.node.emote(.sparkle)
            r.nextDecision = time + 3
        }
    }

    /// Two friends meet: face each other, a hop and hearts.
    private func greet(_ i: Int, _ friendID: UUID, at time: TimeInterval) {
        guard let j = residents.firstIndex(where: { $0.kinID == friendID }), residents[j].napUntil == nil else { return }
        let a = residents[i].node, b = residents[j].node
        a.turn(to: b.position.x > a.position.x ? 1 : -1)
        b.turn(to: a.position.x > b.position.x ? 1 : -1)
        a.play(.happy, at: time)
        a.emote(.heart)
        b.run(.wait(forDuration: 0.35)) { [weak self] in
            guard let self else { return }
            b.play(.happy, at: self.currentTime)
            b.emote(Bool.random() ? .heart : .note)
        }
        residents[i].nextDecision = time + 3.5
        residents[j].nextDecision = time + 4
    }

    // MARK: The player's hand (living den: design doc "Touch")

    /// Living den callbacks, wired up by DenView to the game store.
    var onTouch: ((UUID, DenTouch) -> Void)?
    /// Something happened that might grant a wish (dropped on the cushion, petted, set next to a friend...).
    var onWishAction: ((UUID, Wish.Kind) -> Void)?
    /// The player put an animal down here (x as a share of the meadow, depth 0...1).
    var onRest: ((UUID, Double, Double) -> Void)?
    var onFavoriteDecor: ((UUID) -> Void)?
    /// An animal was tapped: show its tag at this point (scene coordinates, above its head).
    var onSelect: ((UUID, CGPoint) -> Void)?

    private struct Hand {
        enum Mode { case undecided, petting, holding, ground }
        var kinID: UUID?
        var start: CGPoint
        var startTime: TimeInterval
        var samples: [(p: CGPoint, t: TimeInterval)]
        var mode: Mode = .undecided
        var lastDX: CGFloat = 0
        var strokeTravel: CGFloat = 0
        var strokes = 0
        var travel: CGFloat = 0
    }
    private var hand: Hand?

    private static let pickUpDelay: TimeInterval = 0.35
    private static let gatherDelay: TimeInterval = 0.55
    private static let dragSlop: CGFloat = 14
    /// Canvas pixels from the feet up to where the finger holds (the scruff), and the lowest held lift.
    private static let grip: CGFloat = 330, minLift: CGFloat = 200

    private func residentIndex(_ id: UUID?) -> Int? { id.flatMap { id in residents.firstIndex { $0.kinID == id } } }
    private func isAsleep(_ r: Resident) -> Bool { timeOfDay.isSleepy || r.napUntil != nil }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat = 1) {
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }

    /// Called every frame: a finger resting on an animal picks it up; resting on the grass gathers everyone.
    private func checkLongPress(at time: TimeInterval) {
        guard var h = hand, h.mode == .undecided, h.travel < Self.dragSlop else { return }
        if let i = residentIndex(h.kinID), time - h.startTime >= Self.pickUpDelay {
            h.mode = .holding
            hand = h
            pickUp(i, at: h.start)
        } else if h.kinID == nil, time - h.startTime >= Self.gatherDelay {
            h.mode = .ground
            hand = h
            gather(at: h.start)
        }
    }

    // MARK: Tap, boop, call

    private func tap(_ i: Int, at p: CGPoint) {
        let r = residents[i]
        let node = r.node
        onSelect?(r.kinID, CGPoint(x: node.position.x, y: node.calculateAccumulatedFrame().maxY))
        if isAsleep(r) {
            // Sleepy ones just wiggle and keep dozing.
            node.bounce(0.06)
            node.emote(.sleepy)
            return
        }
        let region = node.petRegion(at: convert(p, to: node))
        let t = r.personality?.temperament
        haptic(.light, 0.6)
        if region == .head || region == .chin {
            // A boop on the nose.
            node.perform(.perk, at: currentTime)
            node.bounce(0.07)
            node.emote(t == .grumpy ? .huff : t == .shy ? .question : .wow)
            onTouch?(r.kinID, .boop)
        } else {
            switch t {
            case .grumpy?: node.perform(.look, at: currentTime); node.emote(.huff)
            case .shy?: node.turn(to: -node.facing); node.perform(.perk, at: currentTime); node.emote(.question)
            case .showoff?, .bold?: node.play(.happy, at: currentTime); node.emote(.sparkle)
            case .dreamy?: node.perform(.look, at: currentTime); node.emote(.note)
            default: node.play(.happy, at: currentTime); node.emote(.heart)
            }
            onTouch?(r.kinID, .tap)
        }
        residents[i].nextDecision = max(residents[i].nextDecision, currentTime + 2.5)
    }

    /// Where on the grass a screen point is (clamped to the meadow, never in the pond).
    private func groundSpot(_ p: CGPoint) -> (x: CGFloat, depth: CGFloat) {
        var x = min(walkRange.upperBound, max(walkRange.lowerBound, p.x))
        var d = min(1, max(0, depth(atSceneY: p.y)))
        if inPond(x: x, depth: d) { d = min(1, d + 0.3); if inPond(x: x, depth: d) { x += Canvas.pond.width * artScale * 0.6 } }
        return (min(walkRange.upperBound, x), d)
    }

    private func ripple(at p: CGPoint, big: Bool) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: 40, height: 16))
        ring.position = p
        ring.strokeColor = UIColor(white: 1, alpha: 0.9)
        ring.lineWidth = 3
        ring.zPosition = 1040
        addChild(ring)
        let grow = SKAction.group([.scale(to: big ? 5 : 3, duration: 0.5), .fadeOut(withDuration: 0.5)])
        grow.timingMode = .easeOut
        ring.run(.sequence([grow, .removeFromParent()]))
    }

    private func isFree(_ r: Resident) -> Bool { !r.held && !r.airborne && !isAsleep(r) && r.activityUntil == nil }

    /// Tap the grass: the most curious animal nearby trots over.
    private func call(at p: CGPoint) {
        ripple(at: p, big: false)
        let spot = groundSpot(p)
        func eagerness(_ r: Resident) -> CGFloat {
            let base: CGFloat = switch r.personality?.temperament {
            case .curious?: 4; case .playful?: 3; case .bold?, .hungry?: 2; case .shy?: 0.3; case .grumpy?: 0.5; default: 1
            }
            return base / (1 + abs(r.node.position.x - spot.x) / max(1, size.width))
        }
        guard let i = residents.indices.filter({ isFree(residents[$0]) }).max(by: { eagerness(residents[$0]) < eagerness(residents[$1]) })
        else { return }
        residents[i].node.perform(.perk, at: currentTime)
        residents[i].target = spot
        residents[i].visiting = nil
        residents[i].node.play(.walk, at: currentTime)
        residents[i].nextDecision = currentTime + 6
    }

    /// Hold the grass: everyone awake gathers round.
    private func gather(at p: CGPoint) {
        ripple(at: p, big: true)
        haptic(.medium)
        let spot = groundSpot(p)
        let free = residents.indices.filter { isFree(residents[$0]) }
        let gap = Canvas.creatureWidth * artScale * 0.35
        for (n, i) in free.enumerated() {
            let side: CGFloat = n % 2 == 0 ? -1 : 1
            let ring = CGFloat(n / 2 + 1)
            let x = min(walkRange.upperBound, max(walkRange.lowerBound, spot.x + side * ring * gap))
            let d = min(1, max(0, spot.depth + (n % 3 == 0 ? 0.08 : -0.08)))
            residents[i].target = inPond(x: x, depth: d) ? spot : (x: x, depth: d)
            residents[i].visiting = nil
            residents[i].node.play(.walk, at: currentTime)
            residents[i].nextDecision = currentTime + 8
            residents[i].node.run(.wait(forDuration: 0.1 * Double(n))) { [weak node = residents[i].node] in node?.emote(.heart) }
        }
    }

    // MARK: Petting

    private func pet(_ i: Int, at p: CGPoint, dx: CGFloat, dy: CGFloat) {
        guard var h = hand else { return }
        let r = residents[i]
        let node = r.node
        h.strokeTravel += abs(dx) + abs(dy)
        let reversed = abs(dx) > 2 && h.lastDX != 0 && (dx > 0) != (h.lastDX > 0)
        if abs(dx) > 2 { h.lastDX = dx }
        guard reversed || h.strokeTravel > 80 else { hand = h; return }
        h.strokeTravel = 0
        h.strokes += 1
        hand = h

        let local = convert(p, to: node)
        let region = node.petRegion(at: local)
        let sweet = region == r.personality?.sweetSpot
        if isAsleep(r) {
            // A tickle: giggles in its sleep.
            node.bounce(0.08)
            if h.strokes % 3 == 0 { node.emote(.sleepy) }
            return
        }
        node.floatHeart(at: local, big: sweet)
        haptic(sweet ? .medium : .soft, sweet ? 0.9 : 0.5)
        // Grumpy ones pretend not to like it for a couple of strokes, then melt.
        if r.personality?.temperament == .grumpy, h.strokes <= 2 {
            node.play(.wriggle, at: currentTime)
            if h.strokes == 1 { node.emote(.huff) }
        } else if node.animator.current != .bliss {
            node.play(.bliss, at: currentTime)
        }
        if sweet, h.strokes % 2 == 0 { node.bounce(-0.06) }
        residents[i].target = nil
        residents[i].nextDecision = currentTime + 4
        if h.strokes % 4 == 0 {
            let firstFind = sweet && !(r.personality?.knows(.sweetSpot) ?? true)
            onTouch?(r.kinID, sweet ? .sweetSpot : .pet)
            onWishAction?(r.kinID, .pet(region))
            if firstFind { node.emote(.star) }
        }
    }

    private func endPet(_ i: Int) {
        let node = residents[i].node
        guard node.animator.current == .bliss else { return }
        node.play(.idle, at: currentTime)
        node.bounce(0.05)
        node.emote(.heart)
        residents[i].nextDecision = currentTime + 3
    }

    // MARK: Pick up, carry, drop, toss

    private func pickUp(_ i: Int, at p: CGPoint) {
        var r = residents[i]
        r.held = true
        r.target = nil; r.napUntil = nil; r.visiting = nil; r.flying = false; r.activityUntil = nil
        residents[i] = r
        let node = r.node
        node.removeAllActions()
        node.play(.held, at: currentTime)
        node.bounce(0.12)
        haptic(.medium)
        hold(i, at: p)
        // How it feels about being picked up.
        let t = r.personality?.temperament
        switch t {
        case .grumpy?, .playful?:
            node.play(.wriggle, at: currentTime)
            node.emote(t == .grumpy ? .huff : .note)
            node.run(.wait(forDuration: 1.0)) { [weak self, weak node] in
                guard let self, let node, self.residents.first(where: { $0.node === node })?.held == true else { return }
                node.play(.held, at: self.currentTime)
            }
        case .shy?: node.emote(.question)
        case .showoff?, .bold?: node.emote(.sparkle)
        case .sleepy?, .cuddly?: node.emote(.heart)
        default: if Bool.random() { node.emote(.heart) }
        }
        onTouch?(r.kinID, .play)
    }

    /// Keep a held animal under the finger: its ground spot follows the finger, and lifting the finger
    /// above the meadow lifts the animal higher.
    private func hold(_ i: Int, at p: CGPoint) {
        var r = residents[i]
        let s = scale(r, depth: r.depth)
        let ground = p.y - (Self.grip + Self.minLift) * s
        r.depth = min(1, max(0, depth(atSceneY: ground)))
        let x = min(walkRange.upperBound, max(walkRange.lowerBound, p.x))
        if abs(x - r.node.position.x) > 3 { r.node.turn(to: x > r.node.position.x ? 1 : -1) }
        r.node.position.x = x
        residents[i] = r
        place(r)
        r.node.lift = max(Self.minLift, (p.y - laneY(r.depth)) / scale(r, depth: r.depth) - Self.grip)
    }

    private func release(_ i: Int, velocity v: CGVector) {
        let speed = hypot(v.dx, v.dy)
        residents[i].held = false
        residents[i].airborne = true
        if speed > 900 { toss(i, velocity: v) } else { fall(i) }
    }

    /// Let go gently: it drops onto the grass below.
    private func fall(_ i: Int) {
        let node = residents[i].node
        let start = node.lift
        let duration = max(0.12, min(0.4, Double(sqrt(start / 2400))))
        let drop = SKAction.customAction(withDuration: duration) { n, t in
            let f = t / CGFloat(duration)
            (n as? CreatureNode)?.lift = start * (1 - f * f)
        }
        node.run(.sequence([drop, .run { [weak self] in self?.land(node, tossed: false) }]))
    }

    /// A gentle toss: a short arc and a tumble, always landing on its feet. Speed is capped so it reads as play.
    private func toss(_ i: Int, velocity v: CGVector) {
        let node = residents[i].node
        let startX = node.position.x, startLift = node.lift
        let dx = max(-size.width * 0.35, min(size.width * 0.35, v.dx * 0.3))
        let endX = min(walkRange.upperBound, max(walkRange.lowerBound, startX + dx))
        let height = min(650, 300 + abs(v.dy) * 0.15)
        let spin: CGFloat = (dx >= 0 ? -1 : 1) * 2 * .pi
        let duration = 0.75
        node.emote(.wow)
        haptic(.light)
        let arc = SKAction.customAction(withDuration: duration) { n, t in
            guard let n = n as? CreatureNode else { return }
            let f = t / CGFloat(duration)
            n.position.x = startX + (endX - startX) * f
            n.lift = startLift * (1 - f) + height * 4 * f * (1 - f)
            n.zRotation = spin * f
        }
        node.run(.sequence([arc, .run { [weak self] in self?.land(node, tossed: true) }]))
    }

    /// Feet back on the grass. What happens next depends on where it landed and who it is.
    private func land(_ node: CreatureNode, tossed: Bool) {
        guard let i = residents.firstIndex(where: { $0.node === node }) else { return }
        node.lift = 0
        node.zRotation = 0
        residents[i].airborne = false
        var r = residents[i]
        place(r)
        node.bounce(tossed ? -0.18 : -0.12)
        haptic(.light, 0.7)
        let t = currentTime
        defer {
            residents[i] = r
            onRest?(r.kinID, walkShare(node.position.x), Double(r.depth))
        }
        // Left somewhere on purpose: hang out here for a while.
        r.nextDecision = t + .random(in: 20...35)
        if timeOfDay.isSleepy { node.play(.sleep, at: t); return }

        let x = node.position.x
        let decor = decorNodes.values.first { n in
            guard let d = n.userData?["depth"] as? Double else { return false }
            let reach = Canvas.decorWidth * artScale * depthScale(CGFloat(d)) * 0.45
            return abs(n.position.x - x) < reach && abs(CGFloat(d) - r.depth) < 0.3
        }
        let item = decor?.userData?["item"] as? String
        if let item, item == r.personality?.favoriteDecor {
            node.emote(.star)
            onFavoriteDecor?(r.kinID)
        }

        if inPond(x: x, depth: r.depth) || item == "pond" {
            // A splash. Some love it; cats and anyone who hates getting wet do not.
            let hates = r.personality?.quirk == .hatesGettingWet || r.species == "cat" || r.species.hasSuffix("cat")
            node.play(hates ? .wriggle : .happy, at: t)
            node.emote(hates ? .huff : .sparkle)
            node.run(.wait(forDuration: 1.1)) { [weak self, weak node] in
                guard let self, let node else { return }
                node.play(.shake, at: self.currentTime)
            }
            onWishAction?(r.kinID, .pond)
            // Then climb out onto the grass.
            var out = (x: x, depth: min(1, r.depth + 0.35))
            if inPond(x: out.x, depth: out.depth) { out.x = x + Canvas.pond.width * artScale * 0.6 }
            r.target = (min(walkRange.upperBound, max(walkRange.lowerBound, out.x)), out.depth)
            r.activityUntil = nil
            r.nextDecision = t + 2.2
            node.run(.wait(forDuration: 2.2)) { [weak self, weak node] in
                guard let self, let node else { return }
                node.play(.walk, at: self.currentTime)
            }
            return
        }
        switch item {
        case "bed_cushion"?:
            node.play(.sleep, at: t)
            r.napUntil = t + .random(in: 10...16)
            onWishAction?(r.kinID, .nap)
            return
        case "food_bowl"?:
            node.play(.eat, at: t)
            r.activityUntil = t + 2.4
            if r.personality?.temperament == .hungry { node.emote(.heart) }
            return
        case "bench"?, "rock"?:
            node.play(.sit, at: t)
            r.activityUntil = t + .random(in: 6...10)
            return
        default: break
        }

        // Set down next to a friend: they say hi.
        let gap = Canvas.creatureWidth * artScale * 0.7 * depthScale(r.depth)
        if let j = residents.indices.first(where: { $0 != i && isFree(residents[$0])
            && abs(residents[$0].node.position.x - x) < gap && abs(residents[$0].depth - r.depth) < 0.2 }) {
            residents[i] = r
            greet(i, residents[j].kinID, at: t)
            r = residents[i]
            r.nextDecision = t + .random(in: 20...35)
            onWishAction?(r.kinID, .sitWith(residents[j].kinID))
            return
        }

        let temperament = r.personality?.temperament
        if tossed {
            switch temperament {
            case .playful?, .showoff?, .bold?: node.play(.happy, at: t); node.emote(.wow)   // "again!"
            case .grumpy?: node.play(.shake, at: t); node.emote(.huff)
            default: node.play(.shake, at: t); if Bool.random() { node.emote(.heart) }
            }
            r.nextDecision = t + 3
            return
        }
        switch temperament {
        case .cuddly?: node.emote(.heart)
        case .shy?: node.emote(.question)
        case .grumpy?: node.emote(.huff)
        case .playful?: node.play(.happy, at: t)
        case .sleepy?: node.play(.sit, at: t); r.activityUntil = t + 6
        default: node.perform(.perk, at: t)
        }
    }

    // MARK: Touch events

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let p = touch.location(in: self)
        if isArranging {
            if let (id, node) = decorHit(p) {
                dragging = (id, node)
                node.alpha = 0.8
                node.run(.scale(by: 1.08, duration: 0.1))
            }
            return
        }
        let hit = residents.filter { !$0.airborne }.sorted(by: { $0.depth > $1.depth })
            .first { $0.node.hitTest(touch.location(in: $0.node)) }
        hand = Hand(kinID: hit?.kinID, start: p, startTime: currentTime, samples: [(p, currentTime)])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let p = touch.location(in: self)
        if isArranging {
            guard let d = dragging else { return }
            let half = size.width * 0.45
            let depth = nearestRow(p.y)
            d.node.position = CGPoint(x: min(half, max(-half, p.x)), y: laneY(depth))
            d.node.zPosition = 10 + depth * 800 - 1
            d.node.setScale(depthScale(depth) * Canvas.decorWidth * artScale / 256 * 1.08)
            return
        }
        guard var h = hand else { return }
        let last = h.samples.last?.p ?? p
        h.samples.append((p, currentTime))
        if h.samples.count > 8 { h.samples.removeFirst() }
        h.travel = hypot(p.x - h.start.x, p.y - h.start.y)
        if h.mode == .undecided, h.travel >= Self.dragSlop { h.mode = h.kinID == nil ? .ground : .petting }
        hand = h
        guard let i = residentIndex(h.kinID) else { return }
        switch h.mode {
        case .petting: pet(i, at: p, dx: p.x - last.x, dy: p.y - last.y)
        case .holding: hold(i, at: p)
        default: break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isArranging {
            guard let d = dragging else { return }
            dragging = nil
            d.node.alpha = 1
            let x = Double(d.node.position.x / (size.width * 0.9) + 0.5)
            let depth = Double(nearestRow(d.node.position.y))
            var data = d.node.userData ?? [:]
            data["x"] = min(1, max(0, x))
            data["depth"] = depth
            d.node.userData = data
            onDecorMoved?(d.id, min(1, max(0, x)), depth)
            return
        }
        guard let h = hand else { return }
        hand = nil
        let p = touches.first?.location(in: self) ?? h.start
        let i = residentIndex(h.kinID)
        switch (h.mode, i) {
        case (.undecided, let i?): tap(i, at: p)
        case (.undecided, nil): if !timeOfDay.isSleepy { call(at: p) } else { ripple(at: p, big: false) }
        case (.petting, let i?): endPet(i)
        case (.holding, let i?):
            // Fling speed from the last tenth of a second.
            let recent = h.samples.filter { currentTime - $0.t < 0.1 }
            var v = CGVector.zero
            if let a = recent.first, let b = recent.last, b.t - a.t > 0.01 {
                v = CGVector(dx: (b.p.x - a.p.x) / CGFloat(b.t - a.t), dy: (b.p.y - a.p.y) / CGFloat(b.t - a.t))
            }
            release(i, velocity: v)
        default: break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let h = hand, h.mode == .holding, let i = residentIndex(h.kinID) {
            hand = nil
            release(i, velocity: .zero)
            return
        }
        hand = nil
        touchesEnded(touches, with: event)
    }

    // MARK: Wishes and celebrations

    private var wishBubbles: [UUID: SKNode] = [:]

    /// A small thought bubble bobs over each animal with an open wish (tap the animal to read it).
    func showWishes(_ kinIDs: Set<UUID>) {
        for (id, b) in wishBubbles where !kinIDs.contains(id) { b.removeFromParent(); wishBubbles[id] = nil }
        for r in residents where kinIDs.contains(r.kinID) && wishBubbles[r.kinID] == nil {
            let b = SKSpriteNode(texture: Self.thoughtTexture)
            b.size = CGSize(width: 150, height: 150)
            let head = r.node.spec.pivot(.head).map { CGPoint(x: CGFloat($0.x - r.node.spec.canvas / 2), y: CGFloat(r.node.spec.canvas / 2 - $0.y)) } ?? .zero
            b.position = CGPoint(x: head.x - 60, y: head.y + 420)
            b.zPosition = 65
            let bob = SKAction.sequence([.moveBy(x: 0, y: 18, duration: 1.1), .moveBy(x: 0, y: -18, duration: 1.1)])
            bob.timingMode = .easeInEaseOut
            b.run(.repeatForever(bob))
            r.node.addChild(b)
            wishBubbles[r.kinID] = b
        }
    }

    /// A wish came true: hearts and a star over that animal.
    func celebrate(_ kinID: UUID) {
        guard let i = residentIndex(kinID) else { return }
        let node = residents[i].node
        if !residents[i].held && !residents[i].airborne && !isAsleep(residents[i]) { node.play(.happy, at: currentTime) }
        node.emote(.star)
        for k in 0..<5 {
            node.run(.wait(forDuration: 0.12 * Double(k))) { [weak node] in
                node?.floatHeart(at: CGPoint(x: .random(in: -150...150), y: .random(in: 0...200)), big: k == 2)
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private static let thoughtTexture: SKTexture = {
        let w: CGFloat = 120
        let ink = UIColor(red: 0.23, green: 0.16, blue: 0.12, alpha: 1)
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: w)).image { _ in
            let cream = UIColor(red: 1, green: 0.99, blue: 0.97, alpha: 1)
            let shapes = [UIBezierPath(ovalIn: CGRect(x: 14, y: 8, width: 92, height: 74)),
                          UIBezierPath(ovalIn: CGRect(x: 66, y: 86, width: 18, height: 16)),
                          UIBezierPath(ovalIn: CGRect(x: 82, y: 104, width: 10, height: 10))]
            ink.setStroke(); cream.setFill()
            for s in shapes { s.lineWidth = 6; s.stroke(); s.fill() }
            let config = UIImage.SymbolConfiguration(pointSize: 34, weight: .black)
            if let sym = UIImage(systemName: "sparkles", withConfiguration: config)?
                .withTintColor(UIColor(red: 1, green: 0.73, blue: 0.22, alpha: 1), renderingMode: .alwaysOriginal) {
                sym.draw(in: CGRect(x: 60 - sym.size.width / 2, y: 45 - sym.size.height / 2, width: sym.size.width, height: sym.size.height))
            }
        }
        return SKTexture(image: img)
    }()

    // MARK: Arranging decor

    /// While true, dragging a decor item moves it (left/right, and between the three rows).
    var isArranging = false {
        didSet { decorNodes.values.forEach { $0.alpha = 1 }; dragging = nil; hand = nil }
    }
    /// Called when a drag ends: the item's id, new x (0...1) and row depth (0, 0.45 or 0.9).
    var onDecorMoved: ((UUID, Double, Double) -> Void)?
    private var dragging: (id: UUID, node: SKNode)?
    private static let rows: [CGFloat] = [0, 0.45, 0.9]

    private func decorHit(_ p: CGPoint) -> (UUID, SKNode)? {
        decorNodes.sorted { $0.value.zPosition > $1.value.zPosition }
            .first { $0.value.calculateAccumulatedFrame().insetBy(dx: -12, dy: -12).contains(p) }
            .map { ($0.key, $0.value) }
    }

    private func nearestRow(_ y: CGFloat) -> CGFloat {
        Self.rows.min { abs(laneY($0) - y) < abs(laneY($1) - y) } ?? 0.45
    }
}
