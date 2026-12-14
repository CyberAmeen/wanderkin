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
        /// Phase 2 errands: walking to a treat on the grass, to nap beside a best friend, to the bowl at
        /// mealtime, to watch the top, to chase the ball, or fetching the stick.
        var claimedTreat: UUID?
        var napOnArrival = false
        var mealtime = false
        var watching = false
        var chasing = false
        var fetching = false
    }

    // MARK: Canvas geometry (art pixels, y down from the top of the 2160×2340 canvas)

    private enum Canvas {
        static let size = CGSize(width: 2160, height: 2340)
        /// The meadow band the animals walk in: back row (by the door) to front row.
        /// Sky Island den art (Dec 13, art/den/v3-skyisland): meadow square at canvas x 230-1930, rows 640-2340, door step ~1600.
        static let backY: CGFloat = 1630
        static let frontY: CGFloat = 2255
        static let minX: CGFloat = 330
        static let maxX: CGFloat = 1830
        /// The pond (animals don't stand in it).
        static let pond = CGRect(x: 1250, y: 1690, width: 610, height: 280)
        static let nest = CGPoint(x: 828, y: 1663)
        static let window = CGPoint(x: 1406, y: 1325)
        static let lantern = CGPoint(x: 936, y: 1373)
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
        layoutCampfire()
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
            if timeOfDay == .night, size.width > 0 { let c = campfireSpot(i); x = c.x; depth = c.depth }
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
        layoutBuddyMark()
    }

    // MARK: Walking buddy

    /// The kin you're walking with. It gets a glowing gold ring on the grass and a little walking badge over its
    /// head, so it's obvious at a glance (Amin, Dec 13).
    var buddyID: UUID? { didSet { if buddyID != oldValue { layoutBuddyMark() } } }
    private var buddyMark: (id: UUID, ring: SKNode, badge: SKNode)?

    private func layoutBuddyMark() {
        if let m = buddyMark, m.id == buddyID, m.ring.scene != nil, residents.contains(where: { $0.kinID == m.id }) { return }
        buddyMark?.ring.removeFromParent()
        buddyMark?.badge.removeFromParent()
        buddyMark = nil
        guard let id = buddyID, let r = residents.first(where: { $0.kinID == id }) else { return }
        let node = r.node
        // Ring on the grass at the feet (a child of the creature, below its shadow, so it follows it around and
        // stays on the ground when the animal is lifted). Sizes are in the creature's 1024 canvas.
        let ring = SKNode()
        ring.position = CGPoint(x: 0, y: node.groundY)
        ring.zPosition = -11
        let glow = SKShapeNode(ellipseOf: CGSize(width: 640, height: 150))
        glow.fillColor = UIColor(red: 1, green: 0.82, blue: 0.36, alpha: 0.22)
        glow.strokeColor = UIColor(red: 1, green: 0.85, blue: 0.42, alpha: 0.95)
        glow.lineWidth = 14
        glow.glowWidth = 10
        ring.addChild(glow)
        let pulse = SKShapeNode(ellipseOf: CGSize(width: 640, height: 150))
        pulse.fillColor = .clear
        pulse.strokeColor = UIColor(red: 1, green: 0.9, blue: 0.55, alpha: 1)
        pulse.lineWidth = 8
        ring.addChild(pulse)
        pulse.run(.repeatForever(.sequence([
            .group([.scale(to: 1.25, duration: 1.4), .fadeOut(withDuration: 1.4)]),
            .run { [weak pulse] in pulse?.setScale(1); pulse?.alpha = 1 },
            .wait(forDuration: 0.4),
        ])))
        node.addChild(ring)
        // Badge over the head, opposite the wish bubble (which sits up and to the left).
        let badge = SKSpriteNode(texture: Self.buddyBadgeTexture)
        badge.size = CGSize(width: 150, height: 150)
        let head = node.spec.pivot(.head).map { CGPoint(x: CGFloat($0.x - node.spec.canvas / 2), y: CGFloat(node.spec.canvas / 2 - $0.y)) } ?? .zero
        badge.position = CGPoint(x: head.x + 90, y: head.y + 400)
        badge.zPosition = 66
        let bob = SKAction.sequence([.moveBy(x: 0, y: 16, duration: 0.9), .moveBy(x: 0, y: -16, duration: 0.9)])
        bob.timingMode = .easeInEaseOut
        badge.run(.repeatForever(bob))
        node.addChild(badge)
        buddyMark = (id, ring, badge)
    }

    /// A gold coin with an ink outline and a walking figure, like the "Walking" pill in the app.
    private static let buddyBadgeTexture: SKTexture = {
        let w: CGFloat = 120
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: w)).image { ctx in
            let ink = UIColor(red: 0.23, green: 0.16, blue: 0.12, alpha: 1)
            let disc = UIBezierPath(ovalIn: CGRect(x: 8, y: 8, width: w - 16, height: w - 16))
            UIColor(red: 0.91, green: 0.77, blue: 0.42, alpha: 1).setFill()
            disc.fill()
            disc.lineWidth = 7
            ink.setStroke()
            disc.stroke()
            let config = UIImage.SymbolConfiguration(pointSize: 50, weight: .black)
            if let sym = UIImage(systemName: "figure.walk", withConfiguration: config)?.withTintColor(ink, renderingMode: .alwaysOriginal) {
                sym.draw(in: CGRect(x: (w - sym.size.width) / 2, y: (w - sym.size.height) / 2, width: sym.size.width, height: sym.size.height))
            }
        }
        return SKTexture(image: img)
    }()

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
        case .night: tint = Self.mix(UIColor(red: 0.8, green: 0.82, blue: 1.0, alpha: 1), UIColor(red: 0.7, green: 0.72, blue: 0.94, alpha: 1), haze)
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
    private static let nightDecorTint = UIColor(red: 0.66, green: 0.69, blue: 0.95, alpha: 1)

    private func tintDecor(_ node: SKNode) {
        guard let sprite = node as? SKSpriteNode else { return }
        sprite.color = Self.nightDecorTint
        sprite.colorBlendFactor = timeOfDay == .night ? 1 : 0
    }

    /// Night only: drawn right over the crescent painted in den_sky_night (centre ~1610,975 on the canvas,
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
        moonNode.position = point(CGPoint(x: 1610, y: 975))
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
            layoutCampfire()
        }
        if t.isSleepy != wasSleepy {
            if t.isSleepy {
                // Nightfall: everyone drifts over to the campfire, then curls up there.
                if toy != nil { showToy(nil); onToyAway?() }
                gatherAtCampfire()
            } else {
                for r in residents { r.node.play(.idle, at: currentTime) }
            }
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
            if timeOfDay.isSleepy && r.target == nil { continue }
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
                    residents[i] = r; arrived(i); r = residents[i]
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
        updateToy(dt: dt, at: time)
        checkMealtime(at: time)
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
            let best = bestFriends[r.kinID].flatMap { id in others.first { residents[$0].kinID == id } }
            if let j = (best != nil && Double.random(in: 0...1) < 0.7) ? best : others.randomElement() {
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
            // A best friend who's free comes and curls up alongside.
            if let id = bestFriends[r.kinID], let j = residentIndex(id), j != i, isFree(residents[j]), residents[j].target == nil {
                let gap = Canvas.creatureWidth * artScale * 0.45 * depthScale(r.depth)
                let side: CGFloat = residents[j].node.position.x < r.node.position.x ? -1 : 1
                residents[j].target = (min(walkRange.upperBound, max(walkRange.lowerBound, r.node.position.x + side * gap)), r.depth)
                residents[j].napOnArrival = true
                residents[j].visiting = nil
                residents[j].node.play(.walk, at: time)
                onFriendship?(r.kinID, id)
            }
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
        onFriendship?(residents[i].kinID, friendID)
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
        enum Mode { case undecided, petting, holding, ground, toy }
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

    private func isFree(_ r: Resident) -> Bool {
        !r.held && !r.airborne && !isAsleep(r) && r.activityUntil == nil && !r.fetching && !r.chasing && r.claimedTreat == nil
            && !r.mealtime && !r.napOnArrival
    }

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
        dropErrands(i)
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
        if let t = heldTreat {
            // Holding out a treat: tap an animal to feed it, anywhere else to put it on the grass.
            if let id = hit?.kinID, let i = residentIndex(id), !residents[i].held { feed(i, t) } else { putDown(t, at: groundSpot(p)) }
            offerTreat(nil)
            onTreatUsed?()
            return
        }
        if let b = bubbleHit(p) { pop(b, by: nil); return }
        if hit == nil, toyHit(p) {
            hand = Hand(kinID: nil, start: p, startTime: currentTime, samples: [(p, currentTime)], mode: .toy)
            if toy?.kind == .featherWand { moveFeather(to: p) }
            return
        }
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
        if h.mode == .toy {
            if toy?.kind == .featherWand { moveFeather(to: p) }
            return
        }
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
        case (.holding, let i?): release(i, velocity: flingVelocity(h))
        case (.toy, _):
            if toy?.kind == .featherWand { toy?.nextChase = currentTime } else { flickToy(velocity: flingVelocity(h)) }
        default: break
        }
    }

    /// Fling speed from the last tenth of a second.
    private func flingVelocity(_ h: Hand) -> CGVector {
        let recent = h.samples.filter { currentTime - $0.t < 0.1 }
        guard let a = recent.first, let b = recent.last, b.t - a.t > 0.01 else { return .zero }
        return CGVector(dx: (b.p.x - a.p.x) / CGFloat(b.t - a.t), dy: (b.p.y - a.p.y) / CGFloat(b.t - a.t))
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

    // MARK: Living den phase 2: treats, toys, mealtimes, best friends, campfire

    /// A resident ate a treat (the store takes it from the pantry and adds bond).
    var onFeed: ((UUID, DenTreat) -> Void)?
    /// The held-out treat was given or put down (the basket button goes back to normal).
    var onTreatUsed: (() -> Void)?
    /// A toy nobody touched for a while was put back in the basket (or night fell).
    var onToyAway: (() -> Void)?
    /// Two residents spent time together (greeted, played, ate or napped side by side).
    var onFriendship: ((UUID, UUID) -> Void)?
    /// Each resident's best friend (from the store); best friends seek each other out.
    var bestFriends: [UUID: UUID] = [:]

    /// The treat the player is holding out from the basket: tap an animal to feed it, or the grass to put it down.
    private(set) var heldTreat: DenTreat?
    private var heldTreatNode: SKNode?
    private struct GroundTreat { let id = UUID(); let treat: DenTreat; let node: SKNode; let x: CGFloat; let depth: CGFloat; var claimedBy: UUID? }
    private var groundTreats: [GroundTreat] = []

    private struct Toy {
        let kind: DenToy
        let node: SKNode
        var x: CGFloat
        var depth: CGFloat
        var lift: CGFloat = 0
        /// Rolling speed: scene points/s across, depth units/s down the meadow.
        var vx: CGFloat = 0
        var vDepth: CGFloat = 0
        var carriedBy: UUID?
        var lastTouched: TimeInterval
        var nextChase: TimeInterval = 0
    }
    private var toy: Toy?
    private var bubbleNodes: [SKNode] = []
    private var lastMealKey: String?
    private var lastMealCheck: TimeInterval = 0
    private let campfireNode = SKNode()
    /// Where the campfire sits on the den canvas (left of the path, by the door).
    private static let campfire = CGPoint(x: 740, y: 1796)

    static func treatEmoji(_ t: DenTreat) -> String {
        switch t {
        case .berries: "🫐"; case .fish: "🐟"; case .honey: "🍯"; case .seeds: "🌻"
        case .mushrooms: "🍄"; case .acorns: "🌰"; case .starfruit: "⭐️"
        }
    }

    private func treatSprite(_ t: DenTreat) -> SKNode {
        let label = SKLabelNode(text: Self.treatEmoji(t))
        label.fontSize = 120
        label.verticalAlignmentMode = .bottom
        return label
    }

    // MARK: Treats

    /// Hold a treat out (nil puts it back in the basket).
    func offerTreat(_ t: DenTreat?) {
        heldTreatNode?.removeFromParent()
        heldTreatNode = nil
        heldTreat = t
        guard let t, size.width > 0 else { return }
        let node = treatSprite(t)
        node.setScale(artScale * 1.6)
        node.position = CGPoint(x: 0, y: -size.height / 2 + size.height * 0.14)
        node.zPosition = 1080
        let bob = SKAction.sequence([.moveBy(x: 0, y: 14, duration: 0.6), .moveBy(x: 0, y: -14, duration: 0.6)])
        bob.timingMode = .easeInEaseOut
        node.run(.repeatForever(bob))
        addChild(node)
        heldTreatNode = node
        // Hungry ones notice right away.
        for r in residents where isFree(r) && (r.personality?.temperament == .hungry || r.personality?.favoriteTreat == t) {
            r.node.perform(.perk, at: currentTime)
            r.node.play(.beg, at: currentTime)
        }
    }

    /// Feed straight from the hand.
    private func feed(_ i: Int, _ t: DenTreat) {
        let r = residents[i]
        if isAsleep(r) {
            // Asleep: leave it beside them for later.
            r.node.emote(.sleepy)
            putDown(t, at: (r.node.position.x + 40, r.depth))
            return
        }
        eat(i, t)
    }

    private func eat(_ i: Int, _ t: DenTreat) {
        let r = residents[i]
        residents[i].target = nil
        residents[i].activityUntil = currentTime + 2.4
        r.node.play(.eat, at: currentTime)
        let loved = r.personality?.favoriteTreat == t
        r.node.emote(loved ? .star : .heart)
        for k in 0..<(loved ? 4 : 2) {
            r.node.run(.wait(forDuration: 0.3 * Double(k))) { [weak node = r.node] in
                node?.floatHeart(at: CGPoint(x: .random(in: -120...120), y: .random(in: 100...260)), big: loved && k == 1)
            }
        }
        haptic(.soft, 0.7)
        onFeed?(r.kinID, t)
        onWishAction?(r.kinID, .treat(t))
    }

    /// A treat on the grass: the most eager free animal trots over to eat it.
    private func putDown(_ t: DenTreat, at spot: (x: CGFloat, depth: CGFloat)) {
        let node = treatSprite(t)
        node.setScale(artScale * 1.1 * depthScale(spot.depth))
        node.position = CGPoint(x: spot.x, y: laneY(spot.depth))
        node.zPosition = 10 + spot.depth * 800 - 2
        node.setScale(0.01)
        node.run(.scale(to: artScale * 1.1 * depthScale(spot.depth), duration: 0.18))
        addChild(node)
        groundTreats.append(GroundTreat(treat: t, node: node, x: spot.x, depth: spot.depth))
        assignGroundTreats()
    }

    /// Each unclaimed treat on the grass: the most eager free animal trots over to eat it.
    private func assignGroundTreats() {
        for g in groundTreats.indices where groundTreats[g].claimedBy == nil {
            let t = groundTreats[g].treat, x = groundTreats[g].x, d = groundTreats[g].depth
            func eagerness(_ r: Resident) -> CGFloat {
                var e: CGFloat = r.personality?.temperament == .hungry ? 4 : 1
                if r.personality?.favoriteTreat == t { e += 3 }
                return e / (1 + abs(r.node.position.x - x) / max(1, size.width))
            }
            guard let i = residents.indices.filter({ isFree(residents[$0]) && residents[$0].target == nil })
                .max(by: { eagerness(residents[$0]) < eagerness(residents[$1]) }) else { return }
            groundTreats[g].claimedBy = residents[i].kinID
            residents[i].claimedTreat = groundTreats[g].id
            residents[i].target = (min(walkRange.upperBound, max(walkRange.lowerBound, x - 60 * artScale)), d)
            residents[i].visiting = nil
            residents[i].node.play(.walk, at: currentTime)
        }
    }

    /// Let go of whatever a resident was busy with (it was picked up): the treat goes back up for grabs,
    /// a carried stick drops where it is.
    private func dropErrands(_ i: Int) {
        let id = residents[i].kinID
        if let tid = residents[i].claimedTreat, let g = groundTreats.firstIndex(where: { $0.id == tid }) { groundTreats[g].claimedBy = nil }
        residents[i].claimedTreat = nil
        residents[i].chasing = false
        residents[i].fetching = false
        residents[i].watching = false
        residents[i].mealtime = false
        residents[i].napOnArrival = false
        if var stick = toy, stick.carriedBy == id {
            let pos = convert(stick.node.position, from: residents[i].node)
            stick.node.removeFromParent()
            addChild(stick.node)
            stick.carriedBy = nil
            stick.x = min(walkRange.upperBound, max(walkRange.lowerBound, pos.x))
            stick.depth = residents[i].depth
            stick.lift = 0
            stick.node.zRotation = .pi / 2
            toy = stick
            layoutToy()
        }
    }

    /// Bubble under the finger, if any.
    private func bubbleHit(_ p: CGPoint) -> SKNode? {
        bubbleNodes.first { $0.parent != nil && $0.frame.insetBy(dx: -20, dy: -20).contains(p) }
    }

    // MARK: Toys

    /// Bring a toy out into the meadow (nil puts it away).
    func showToy(_ kind: DenToy?) {
        toy?.node.removeFromParent()
        toy = nil
        bubbleNodes.forEach { $0.removeFromParent() }
        bubbleNodes = []
        for i in residents.indices where residents[i].fetching { residents[i].fetching = false }
        guard let kind, size.width > 0 else { return }
        let node = SKSpriteNode(texture: Self.toyTexture(kind))
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(node)
        toy = Toy(kind: kind, node: node, x: walkRange.lowerBound + (walkRange.upperBound - walkRange.lowerBound) * 0.5,
                  depth: 0.75, lastTouched: currentTime)
        layoutToy()
        node.setScale(0.01)
        node.run(.scale(to: toyScale(0.75), duration: 0.2))
        // Curious and playful ones perk up.
        for r in residents where isFree(r) && [.playful, .curious].contains(r.personality?.temperament) {
            r.node.perform(.perk, at: currentTime)
            r.node.emote(.wow)
        }
        if kind == .bubbles { blowBubbles() }
    }

    private func toyScale(_ depth: CGFloat) -> CGFloat { artScale * 1.3 * depthScale(depth) }

    private func layoutToy() {
        guard let t = toy, t.carriedBy == nil else { return }
        t.node.position = CGPoint(x: t.x, y: laneY(t.depth) + t.lift * artScale)
        t.node.zPosition = t.lift > 0 ? 1050 : 10 + t.depth * 800 - 2
        t.node.setScale(toyScale(t.depth))
    }

    private func toyHit(_ p: CGPoint) -> Bool {
        guard let t = toy, t.carriedBy == nil else { return false }
        return t.node.calculateAccumulatedFrame().insetBy(dx: -40, dy: -40).contains(p)
    }

    /// The player kicked, flicked or tapped the toy.
    private func flickToy(velocity v: CGVector) {
        guard var t = toy else { return }
        t.lastTouched = currentTime
        haptic(.light)
        switch t.kind {
        case .ball, .yarn:
            let speed = hypot(v.dx, v.dy)
            let kick = speed < 150 ? CGVector(dx: CGFloat.random(in: -500...500), dy: CGFloat.random(in: -200...200)) : v
            let k: CGFloat = t.kind == .yarn ? 0.6 : 1
            t.vx = max(-1600, min(1600, kick.dx)) * k
            t.vDepth = max(-1.2, min(1.2, -kick.dy / max(1, (Canvas.frontY - Canvas.backY) * artScale))) * k
            t.nextChase = currentTime + 0.3
        case .stick:
            // Throw: an arc to where the flick points, then someone fetches it.
            let dx = max(-size.width * 0.4, min(size.width * 0.4, (abs(v.dx) < 100 ? CGFloat.random(in: -300...300) : v.dx) * 0.35))
            let endX = min(walkRange.upperBound, max(walkRange.lowerBound, t.x + dx))
            let endDepth = min(1, max(0.05, t.depth + (v.dy > 0 ? -0.35 : 0.1)))
            let start = (x: t.x, depth: t.depth)
            let node = t.node
            let duration = 0.7
            let arc = SKAction.customAction(withDuration: duration) { [weak self] _, e in
                guard let self, var tt = self.toy else { return }
                let f = e / CGFloat(duration)
                tt.x = start.x + (endX - start.x) * f
                tt.depth = start.depth + (endDepth - start.depth) * f
                tt.lift = 500 * 4 * f * (1 - f)
                self.toy = tt
                self.layoutToy()
                node.zRotation = -4 * .pi * f
            }
            node.run(.sequence([arc, .run { [weak self] in
                guard let self else { return }
                node.zRotation = .pi / 2
                self.toy?.lift = 0
                self.layoutToy()
                self.fetch()
            }]))
        case .bubbles:
            blowBubbles()
        case .top:
            spinTop(t.node)
            t.nextChase = currentTime
        case .featherWand:
            break
        }
        toy = t
    }

    private func spinTop(_ n: SKNode) {
        n.removeAction(forKey: "spin")
        let wobble = SKAction.sequence([.rotate(toAngle: 0.12, duration: 0.08), .rotate(toAngle: -0.12, duration: 0.08)])
        n.run(.sequence([.repeat(wobble, count: 50), .rotate(toAngle: 0.9, duration: 0.4)]), withKey: "spin")
    }

    /// Someone runs to the stick, carries it back to the front of the meadow and drops it.
    private func fetch() {
        guard let t = toy, t.kind == .stick else { return }
        func eagerness(_ r: Resident) -> CGFloat {
            let base: CGFloat = switch r.personality?.temperament { case .playful?: 4; case .bold?, .curious?: 2; case .grumpy?, .shy?: 0.3; default: 1 }
            return base / (1 + abs(r.node.position.x - t.x) / max(1, size.width))
        }
        guard let i = residents.indices.filter({ isFree(residents[$0]) }).max(by: { eagerness(residents[$0]) < eagerness(residents[$1]) })
        else { return }
        residents[i].fetching = true
        residents[i].target = (t.x, t.depth)
        residents[i].visiting = nil
        residents[i].node.play(.walk, at: currentTime)
        residents[i].node.emote(.wow)
    }

    private func blowBubbles() {
        guard let t = toy else { return }
        for k in 0..<7 {
            let b = SKSpriteNode(texture: Self.bubbleTexture)
            let d = CGFloat.random(in: 70...130) * artScale
            b.size = CGSize(width: d, height: d)
            b.position = CGPoint(x: t.x + CGFloat.random(in: -40...40), y: laneY(t.depth) + 120 * artScale)
            b.zPosition = 1060
            b.alpha = 0
            addChild(b)
            let drift = SKAction.moveBy(x: .random(in: -size.width * 0.35...size.width * 0.35), y: CGFloat.random(in: 250...600) * artScale, duration: .random(in: 6...10))
            drift.timingMode = .easeOut
            b.run(.sequence([.wait(forDuration: 0.25 * Double(k)), .fadeAlpha(to: 0.9, duration: 0.2),
                             .group([drift, .sequence([.wait(forDuration: 5), .fadeOut(withDuration: 1)])]), .removeFromParent()]))
            bubbleNodes.append(b)
        }
        toy?.lastTouched = currentTime
    }

    private func pop(_ b: SKNode, by kinID: UUID?) {
        bubbleNodes.removeAll { $0 === b }
        b.removeAllActions()
        b.run(.sequence([.group([.scale(to: 1.5, duration: 0.12), .fadeOut(withDuration: 0.12)]), .removeFromParent()]))
        haptic(.light, 0.4)
        if let kinID {
            onTouch?(kinID, .toy(.bubbles))
            onWishAction?(kinID, .play(.bubbles))
        }
    }

    /// Feather wand: the feather follows the finger and nearby animals pounce at it.
    private func moveFeather(to p: CGPoint) {
        guard var t = toy, t.kind == .featherWand else { return }
        let spot = groundSpot(p)
        t.x = spot.x
        t.depth = spot.depth
        t.lift = max(0, min(600, (p.y - laneY(spot.depth)) / artScale - 60))
        t.lastTouched = currentTime
        toy = t
        layoutToy()
    }

    /// Per frame: rolling, chasing, pouncing, bubble popping, and putting a forgotten toy away.
    private func updateToy(dt: CGFloat, at time: TimeInterval) {
        bubbleNodes.removeAll { $0.parent == nil }
        guard var t = toy else { return }
        if time - t.lastTouched > 90 && t.carriedBy == nil { showToy(nil); onToyAway?(); return }
        if t.kind == .ball || t.kind == .yarn, t.carriedBy == nil, abs(t.vx) + abs(t.vDepth) > 0.01 {
            t.x += t.vx * dt
            t.depth += t.vDepth * dt
            if t.x < walkRange.lowerBound || t.x > walkRange.upperBound { t.vx = -t.vx * 0.6; t.x = min(walkRange.upperBound, max(walkRange.lowerBound, t.x)) }
            if t.depth < 0 || t.depth > 1 { t.vDepth = -t.vDepth * 0.6; t.depth = min(1, max(0, t.depth)) }
            let friction = pow(t.kind == .yarn ? 0.25 : 0.4, dt)
            t.vx *= friction
            t.vDepth *= friction
            if abs(t.vx) < 8 { t.vx = 0 }
            if abs(t.vDepth) < 0.01 { t.vDepth = 0 }
            t.node.zRotation -= t.vx * dt / (60 * artScale)
            toy = t
            layoutToy()
        }
        guard time >= t.nextChase else { return }
        toy?.nextChase = time + 1.2
        switch t.kind {
        case .ball, .yarn, .featherWand:
            // The keenest free animal goes for it.
            func keen(_ r: Resident) -> CGFloat {
                var base: CGFloat = switch r.personality?.temperament { case .playful?: 4; case .curious?: 2.5; case .grumpy?, .sleepy?: 0.3; default: 1 }
                if t.kind == .yarn, r.species.hasSuffix("cat") { base += 3 }
                if r.personality?.favoriteToy == t.kind { base += 2 }
                return base / (1 + abs(r.node.position.x - t.x) / max(1, size.width))
            }
            let chasing = residents.filter { $0.chasing }.count
            guard chasing < 2, let i = residents.indices.filter({ isFree(residents[$0]) && !residents[$0].chasing })
                .max(by: { keen(residents[$0]) < keen(residents[$1]) }), keen(residents[i]) > 0.4 else { return }
            let side: CGFloat = residents[i].node.position.x < t.x ? -1 : 1
            residents[i].chasing = true
            residents[i].target = (min(walkRange.upperBound, max(walkRange.lowerBound, t.x + side * 70 * artScale)), t.depth)
            residents[i].visiting = nil
            residents[i].node.play(.walk, at: time)
        case .bubbles:
            // Animals under a low bubble hop up and pop it.
            for b in bubbleNodes where b.alpha > 0.5 && b.position.y < laneY(0) + 450 * artScale {
                if let i = residents.indices.first(where: { isFree(residents[$0]) && abs(residents[$0].node.position.x - b.position.x) < 120 * artScale }) {
                    residents[i].node.play(.happy, at: time)
                    residents[i].nextDecision = time + 2
                    let id = residents[i].kinID
                    b.run(.wait(forDuration: 0.35)) { [weak self, weak b] in if let self, let b { self.pop(b, by: id) } }
                    break
                }
            }
        case .top:
            // Everyone nearby gathers round to watch it spin.
            guard t.node.action(forKey: "spin") != nil else { return }
            for i in residents.indices where isFree(residents[i]) && residents[i].target == nil && abs(residents[i].node.position.x - t.x) < size.width * 0.45 {
                let side: CGFloat = residents[i].node.position.x < t.x ? -1 : 1
                residents[i].target = (min(walkRange.upperBound, max(walkRange.lowerBound, t.x + side * CGFloat.random(in: 110...200) * artScale)),
                                       min(1, max(0, t.depth + CGFloat.random(in: -0.12...0.12))))
                residents[i].watching = true
                residents[i].node.play(.walk, at: time)
            }
        case .stick: break
        }
    }

    // MARK: Arrivals

    /// A resident reached its target: finish whatever it walked over for.
    private func arrived(_ i: Int) {
        let t = currentTime
        var r = residents[i]
        defer { residents[i] = r }
        let node = r.node
        if timeOfDay.isSleepy {
            // Gathered at the campfire: a little hum from the dreamy ones, then sleep.
            if r.personality?.temperament == .dreamy || r.personality?.quirk == .humsAtNight { node.emote(.note) }
            node.run(.wait(forDuration: 1.2)) { [weak self, weak node] in
                guard let self, let node else { return }
                node.play(.sleep, at: self.currentTime)
            }
            return
        }
        if let id = r.claimedTreat {
            r.claimedTreat = nil
            if let g = groundTreats.firstIndex(where: { $0.id == id }) {
                let treat = groundTreats[g].treat
                node.turn(to: groundTreats[g].x > node.position.x ? 1 : -1)
                groundTreats[g].node.run(.sequence([.wait(forDuration: 1.6), .fadeOut(withDuration: 0.3), .removeFromParent()]))
                groundTreats.remove(at: g)
                residents[i] = r
                eat(i, treat)
                r = residents[i]
            }
            return
        }
        if r.napOnArrival {
            r.napOnArrival = false
            node.play(.sleep, at: t)
            r.napUntil = t + Double.random(in: 8...14)
            return
        }
        if r.mealtime {
            r.mealtime = false
            node.play(.eat, at: t)
            r.activityUntil = t + Double.random(in: 2.4...4)
            return
        }
        if r.watching {
            r.watching = false
            if let toy { node.turn(to: toy.x > node.position.x ? 1 : -1) }
            node.perform(.perk, at: t)
            node.emote(.wow)
            r.nextDecision = t + 4
            return
        }
        if r.chasing {
            r.chasing = false
            guard var toyNow = toy, toyNow.carriedBy == nil else { return }
            node.turn(to: toyNow.x > node.position.x ? 1 : -1)
            node.play(.happy, at: t)
            if toyNow.kind == .featherWand {
                node.emote(.wow)
            } else if abs(toyNow.x - node.position.x) < 200 * artScale {
                // Bat it away again.
                toyNow.vx = node.facing * CGFloat.random(in: 300...800)
                toyNow.vDepth = CGFloat.random(in: -0.4...0.4)
                toyNow.nextChase = t + 0.8
                toy = toyNow
            }
            onTouch?(r.kinID, .toy(toyNow.kind))
            onWishAction?(r.kinID, .play(toyNow.kind))
            // Playing near someone counts as time together.
            if let j = residents.indices.first(where: { $0 != i && abs(residents[$0].node.position.x - node.position.x) < 260 * artScale }) {
                onFriendship?(r.kinID, residents[j].kinID)
            }
            r.nextDecision = t + 1.5
            return
        }
        if r.fetching, var stick = toy, stick.kind == .stick {
            if stick.carriedBy == nil {
                // Pick the stick up in its mouth and bring it to the front.
                stick.carriedBy = r.kinID
                stick.node.removeFromParent()
                stick.node.zRotation = 0
                stick.node.setScale(1.3 * CGFloat(node.spec.canvas) / Canvas.creatureWidth)
                let head = node.spec.pivot(.head).map { CGPoint(x: CGFloat($0.x - node.spec.canvas / 2) + 200, y: CGFloat(node.spec.canvas / 2 - $0.y) + 40) } ?? .zero
                stick.node.position = head
                stick.node.zPosition = 80
                node.addChild(stick.node)
                toy = stick
                node.emote(.sparkle)
                r.target = (min(walkRange.upperBound, max(walkRange.lowerBound, 0)), 0.85)
                node.play(.walk, at: t)
            } else {
                // Drop it at the front and wait for the next throw.
                r.fetching = false
                let pos = convert(stick.node.position, from: node)
                stick.node.removeFromParent()
                addChild(stick.node)
                stick.carriedBy = nil
                stick.x = pos.x
                stick.depth = r.depth
                stick.lift = 0
                stick.lastTouched = t
                stick.node.zRotation = .pi / 2
                toy = stick
                layoutToy()
                node.play(.happy, at: t)
                node.emote(.heart)
                onTouch?(r.kinID, .toy(.stick))
                onWishAction?(r.kinID, .play(.stick))
                r.nextDecision = t + 6
            }
        }
    }

    // MARK: Mealtimes

    /// At real breakfast, lunch and dinner, everyone gathers at the food bowl (if there is one).
    private func checkMealtime(at time: TimeInterval) {
        guard time - lastMealCheck > 3, !timeOfDay.isSleepy else { return }
        lastMealCheck = time
        assignGroundTreats()
        let now = Date()
        guard let meal = DenMeal.at(now) else { return }
        let key = DayKey.of(now) + meal.rawValue
        guard key != lastMealKey,
              let bowl = decorNodes.values.first(where: { ($0.userData?["item"] as? String) == "food_bowl" }),
              let bowlDepth = bowl.userData?["depth"] as? Double else { return }
        lastMealKey = key
        let diners = residents.indices.filter { isFree(residents[$0]) && residents[$0].claimedTreat == nil }
            .sorted { (residents[$0].personality?.temperament == .hungry ? 0 : 1) < (residents[$1].personality?.temperament == .hungry ? 0 : 1) }
        let gap = Canvas.creatureWidth * artScale * 0.32
        for (n, i) in diners.enumerated() {
            let side: CGFloat = n % 2 == 0 ? -1 : 1
            let x = min(walkRange.upperBound, max(walkRange.lowerBound, bowl.position.x + side * CGFloat(n / 2 + 1) * gap))
            let d = min(1, max(0, CGFloat(bowlDepth) + (n % 3 == 1 ? 0.1 : n % 3 == 2 ? -0.1 : 0)))
            residents[i].target = inPond(x: x, depth: d) ? (x: bowl.position.x, depth: CGFloat(bowlDepth)) : (x: x, depth: d)
            residents[i].mealtime = true
            residents[i].visiting = nil
            residents[i].node.play(.walk, at: time)
            residents[i].node.run(.wait(forDuration: 0.15 * Double(n))) { [weak self, weak node = residents[i].node] in
                guard let self else { return }
                node?.perform(.perk, at: self.currentTime)
            }
        }
        // Eating together is time together.
        for (a, b) in zip(diners, diners.dropFirst()) { onFriendship?(residents[a].kinID, residents[b].kinID) }
    }

    // MARK: Campfire

    private func layoutCampfire() {
        campfireNode.removeAllChildren()
        campfireNode.removeFromParent()
        guard size.width > 0, timeOfDay == .night else { return }
        campfireNode.position = point(Self.campfire)
        campfireNode.zPosition = 10 + 0.23 * 800 - 3
        addChild(campfireNode)
        let s = artScale
        let glow = SKSpriteNode(texture: CreatureNode.softDisc)
        glow.size = CGSize(width: 900 * s, height: 420 * s)
        glow.color = UIColor(red: 1, green: 0.6, blue: 0.25, alpha: 1)
        glow.colorBlendFactor = 1
        glow.alpha = 0.35
        glow.blendMode = .add
        glow.position = CGPoint(x: 0, y: 40 * s)
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.28, duration: 0.5), .fadeAlpha(to: 0.4, duration: 0.6)])))
        campfireNode.addChild(glow)
        let ink = UIColor(red: 0.16, green: 0.13, blue: 0.22, alpha: 1)
        for k in 0..<7 {
            let a = CGFloat(k) / 7 * 2 * .pi
            let stone = SKShapeNode(ellipseOf: CGSize(width: 60 * s, height: 36 * s))
            stone.fillColor = UIColor(red: 0.42, green: 0.42, blue: 0.55, alpha: 1)
            stone.strokeColor = ink
            stone.lineWidth = 4 * s
            stone.position = CGPoint(x: cos(a) * 85 * s, y: sin(a) * 26 * s)
            stone.zPosition = sin(a) > 0 ? -1 : 2
            campfireNode.addChild(stone)
        }
        let logs = SKShapeNode(rectOf: CGSize(width: 130 * s, height: 26 * s), cornerRadius: 12 * s)
        logs.fillColor = UIColor(red: 0.45, green: 0.27, blue: 0.16, alpha: 1)
        logs.strokeColor = ink
        logs.lineWidth = 4 * s
        logs.zRotation = 0.2
        campfireNode.addChild(logs)
        let colors = [UIColor(red: 1, green: 0.45, blue: 0.2, alpha: 1), UIColor(red: 1, green: 0.7, blue: 0.25, alpha: 1),
                      UIColor(red: 1, green: 0.92, blue: 0.55, alpha: 1)]
        for (k, c) in colors.enumerated() {
            let h = CGFloat(150 - k * 40) * s, w = CGFloat(90 - k * 22) * s
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -w / 2, y: 0))
            path.addQuadCurve(to: CGPoint(x: 0, y: h), control: CGPoint(x: -w / 2, y: h * 0.6))
            path.addQuadCurve(to: CGPoint(x: w / 2, y: 0), control: CGPoint(x: w / 2, y: h * 0.6))
            path.closeSubpath()
            let flame = SKShapeNode(path: path)
            flame.fillColor = c
            flame.strokeColor = k == 0 ? ink : .clear
            flame.lineWidth = 4 * s
            flame.position = CGPoint(x: 0, y: 8 * s)
            flame.zPosition = 3 + CGFloat(k)
            let p = 0.18 + 0.05 * Double(k)
            flame.run(.repeatForever(.sequence([.scaleX(to: 0.9, y: 1.1, duration: p), .scaleX(to: 1.05, y: 0.92, duration: p)])))
            campfireNode.addChild(flame)
        }
        // Sparks drifting up.
        let spark = SKAction.run { [weak self] in
            guard let self else { return }
            let d = SKShapeNode(circleOfRadius: 4 * s)
            d.fillColor = UIColor(red: 1, green: 0.85, blue: 0.4, alpha: 1)
            d.strokeColor = .clear
            d.position = CGPoint(x: CGFloat.random(in: -30...30) * s, y: 120 * s)
            d.zPosition = 10
            self.campfireNode.addChild(d)
            d.run(.sequence([.group([.moveBy(x: CGFloat.random(in: -40...40) * s, y: 220 * s, duration: 1.4), .fadeOut(withDuration: 1.4)]), .removeFromParent()]))
        }
        campfireNode.run(.repeatForever(.sequence([spark, .wait(forDuration: 0.35)])))
    }

    /// A spot in the ring round the campfire for the n-th resident.
    private func campfireSpot(_ n: Int) -> (x: CGFloat, depth: CGFloat) {
        let centre = point(Self.campfire)
        let a = CGFloat(n) / CGFloat(max(1, residents.count)) * 2 * .pi + 0.4
        let x = min(walkRange.upperBound, max(walkRange.lowerBound, centre.x + cos(a) * 330 * artScale))
        let d = min(1, max(0, depth(atSceneY: centre.y) + sin(a) * 0.22))
        // The pond is just right of the fire: anyone whose place would be in the water sits on the near side.
        if inPond(x: x, depth: d) { return (max(walkRange.lowerBound, centre.x - 330 * artScale * abs(cos(a))), d) }
        return (x, d)
    }

    /// Nightfall: everyone drifts over to the campfire, then curls up to sleep.
    private func gatherAtCampfire() {
        for i in residents.indices where !residents[i].held && !residents[i].airborne {
            dropErrands(i)
            residents[i].napUntil = nil
            residents[i].activityUntil = nil
            residents[i].visiting = nil
            residents[i].flying = false
            residents[i].target = campfireSpot(i)
            residents[i].node.play(.walk, at: currentTime)
        }
    }

    static func toyTexture(_ kind: DenToy) -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let ink = UIColor(red: 0.23, green: 0.16, blue: 0.12, alpha: 1)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            c.setLineWidth(7)
            c.setStrokeColor(ink.cgColor)
            switch kind {
            case .ball, .yarn:
                let r = CGRect(x: 16, y: 16, width: 96, height: 96)
                (kind == .ball ? UIColor(red: 1, green: 0.38, blue: 0.35, alpha: 1) : UIColor(red: 1, green: 0.6, blue: 0.8, alpha: 1)).setFill()
                c.fillEllipse(in: r)
                if kind == .ball {
                    UIColor(red: 1, green: 0.96, blue: 0.86, alpha: 1).setFill()
                    c.fill(CGRect(x: 16, y: 54, width: 96, height: 20))
                } else {
                    c.setStrokeColor(UIColor(red: 0.85, green: 0.35, blue: 0.6, alpha: 1).cgColor)
                    c.setLineWidth(5)
                    for k in 0..<4 { c.strokeEllipse(in: r.insetBy(dx: CGFloat(k) * 10 + 8, dy: CGFloat(4 - k) * 8 + 4)) }
                    c.setStrokeColor(ink.cgColor)
                    c.setLineWidth(7)
                }
                c.strokeEllipse(in: r)
            case .stick:
                let path = UIBezierPath(roundedRect: CGRect(x: 8, y: 54, width: 112, height: 22), cornerRadius: 11)
                UIColor(red: 0.6, green: 0.4, blue: 0.24, alpha: 1).setFill()
                path.fill(); path.lineWidth = 7; ink.setStroke(); path.stroke()
            case .bubbles:
                let ring = UIBezierPath(ovalIn: CGRect(x: 34, y: 10, width: 60, height: 60))
                ring.lineWidth = 12; UIColor(red: 0.55, green: 0.5, blue: 1, alpha: 1).setStroke(); ring.stroke()
                let handle = UIBezierPath(roundedRect: CGRect(x: 58, y: 66, width: 12, height: 56), cornerRadius: 6)
                UIColor(red: 0.55, green: 0.5, blue: 1, alpha: 1).setFill(); handle.fill()
            case .featherWand:
                let feather = UIBezierPath(ovalIn: CGRect(x: 40, y: 6, width: 48, height: 78))
                UIColor(red: 1, green: 0.73, blue: 0.22, alpha: 1).setFill(); feather.fill()
                feather.lineWidth = 6; ink.setStroke(); feather.stroke()
                let stick = UIBezierPath(roundedRect: CGRect(x: 60, y: 70, width: 8, height: 54), cornerRadius: 4)
                UIColor(red: 0.6, green: 0.4, blue: 0.24, alpha: 1).setFill(); stick.fill()
            case .top:
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 18, y: 50)); path.addLine(to: CGPoint(x: 110, y: 50))
                path.addLine(to: CGPoint(x: 64, y: 120)); path.close()
                UIColor(red: 0.24, green: 0.65, blue: 1, alpha: 1).setFill(); path.fill()
                path.lineWidth = 7; ink.setStroke(); path.stroke()
                let knob = UIBezierPath(roundedRect: CGRect(x: 56, y: 20, width: 16, height: 32), cornerRadius: 6)
                UIColor(red: 1, green: 0.73, blue: 0.22, alpha: 1).setFill(); knob.fill(); knob.lineWidth = 6; knob.stroke()
            }
        }
        return SKTexture(image: img)
    }

    static let bubbleTexture: SKTexture = {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { ctx in
            let c = ctx.cgContext
            UIColor(red: 0.8, green: 0.92, blue: 1, alpha: 0.35).setFill()
            c.fillEllipse(in: CGRect(x: 6, y: 6, width: 84, height: 84))
            c.setStrokeColor(UIColor(red: 0.55, green: 0.75, blue: 1, alpha: 0.9).cgColor)
            c.setLineWidth(4)
            c.strokeEllipse(in: CGRect(x: 6, y: 6, width: 84, height: 84))
            UIColor(white: 1, alpha: 0.9).setFill()
            c.fillEllipse(in: CGRect(x: 24, y: 20, width: 20, height: 14))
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
