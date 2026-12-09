import SpriteKit
import UIKit

/// The den: a little garden where all your Wanderkin wander, play and nap.
/// The sky follows the real time of day, and everyone sleeps at night.
final class DenScene: SKScene {
    private struct Resident {
        let kinID: UUID
        let node: CreatureNode
        var depth: CGFloat
        var targetX: CGFloat?
        var nextDecision: TimeInterval = 0
    }

    private var residents: [Resident] = []
    private var decorNodes: [UUID: SKNode] = [:]
    private let skyNode = SKSpriteNode()
    private let celestial = SKShapeNode(circleOfRadius: 34)
    private var hasSkyArt = false
    private let starsNode = SKNode()
    private let groundNode = SKNode()
    private var timeOfDay: TimeOfDay = .day
    private var lastTime: TimeInterval = 0
    private var currentTime: TimeInterval = 0
    /// Most animals shown at once (each one is 9 textures).
    static let maxResidents = 8

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        skyNode.zPosition = -100
        celestial.zPosition = -90
        celestial.strokeColor = .clear
        starsNode.zPosition = -95
        groundNode.zPosition = -50
        [skyNode, starsNode, celestial, groundNode].forEach(addChild)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        setTime(TimeOfDay.at(Date()))
        drawGround()
    }

    // MARK: Layout

    /// Where the grass surface sits on screen.
    private var groundY: CGFloat { -size.height * 0.15 }

    /// Sky and ground art share one layout (2048×1024 source, shipped at 1024×512):
    /// the ground sits 110px (bundle scale) below the sky, its grass surface 350px down the ground image.
    private lazy var groundImage: UIImage? = Self.denImage("den_ground")
    /// Night Atlas version of the ground (indigo), used at night.
    private lazy var groundNightImage: UIImage? = Self.denImage("den_ground_night")

    private static func denImage(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Den") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    /// At night decor is multiplied toward indigo so it sits in the Night Atlas palette (art thread's value).
    private static let nightDecorTint = UIColor(red: 0.42, green: 0.45, blue: 0.75, alpha: 1)

    private func tintDecor(_ node: SKNode) {
        guard let sprite = node as? SKSpriteNode else { return }
        sprite.color = Self.nightDecorTint
        sprite.colorBlendFactor = timeOfDay == .night ? 1 : 0
    }
    /// Scale for the sky/ground art: big enough to fill the width and the sky above the grass.
    private var artScale: CGFloat {
        guard size.height > 0 else { return 1 }
        return max(size.width / 1024, (size.height / 2 - groundY) / 460)
    }
    private var skyCenterY: CGFloat { groundY + 204 * artScale }
    /// How far the rows spread down from the back row (inside the grass band).
    private var laneSpread: CGFloat { groundImage == nil ? size.height * 0.16 : 36 * artScale }

    /// Back row (depth 0) sits higher and smaller; front row (1) lower and bigger.
    private func laneY(_ depth: CGFloat) -> CGFloat { groundY - depth * laneSpread }
    private func depthScale(_ depth: CGFloat) -> CGFloat { 0.75 + 0.25 * depth }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size.width > 0 else { return }
        drawSky()
        drawGround()
        for r in residents { place(r) }
    }

    // MARK: Contents

    /// Show these Wanderkin (first `maxResidents`) and decor. Keeps animals that are already here.
    func update(kin: [Wanderkin], decor: [PlacedDecor]) {
        let wanted = Array(kin.prefix(Self.maxResidents))
        let wantedIDs = Set(wanted.map(\.id))
        residents.filter { !wantedIDs.contains($0.kinID) }.forEach { $0.node.removeFromParent() }
        residents.removeAll { !wantedIDs.contains($0.kinID) }
        for (i, k) in wanted.enumerated() where !residents.contains(where: { $0.kinID == k.id }) {
            guard let art = CreatureLibrary.artSpecies(for: k.species),
                  let spec = try? CreatureLibrary.loadSpec(art),
                  let rig = try? CreatureLibrary.loadRig(spec.rig),
                  let textures = try? CreatureLibrary.textures(for: spec, rig: rig, morph: k.morph,
                                                                coat: CreatureLibrary.usableCoat(k.coat, species: k.species, art: art), maxPixels: 512) else { continue }
            let node = CreatureNode(spec: spec, rig: rig, textures: textures)
            if k.morph == .starlit { node.addStarFreckles(seed: k.starSeed ?? 1, constellation: k.constellation) }
            node.tintEyes(morph: k.morph, carried: k.carried)
            let depth = CGFloat(i % 3) / 2 * 0.8 + 0.1
            node.position.x = CGFloat.random(in: -0.35...0.35) * size.width
            node.facing = Bool.random() ? 1 : -1
            addChild(node)
            let r = Resident(kinID: k.id, node: node, depth: depth)
            residents.append(r)
            place(r)
            node.play(timeOfDay.isSleepy ? .sleep : .idle, at: currentTime)
        }

        let wantedDecor = Set(decor.map(\.id))
        for (id, node) in decorNodes where !wantedDecor.contains(id) { node.removeFromParent(); decorNodes[id] = nil }
        for d in decor {
            let node = decorNodes[d.id] ?? makeDecorNode(d.item)
            if decorNodes[d.id] == nil { addChild(node); decorNodes[d.id] = node }
            tintDecor(node)
            let depth = CGFloat(d.depth)
            node.position = CGPoint(x: (CGFloat(d.x) - 0.5) * size.width * 0.9, y: laneY(depth))
            // Decor art is 256px with the item standing on the bottom edge; ~1/3 screen wide at the front.
            node.setScale(depthScale(depth) * size.width * 0.32 / 256)
            node.zPosition = depth * 100 - 1
        }
    }

    private func place(_ r: Resident) {
        let scale = min(size.width * 0.3, size.height * 0.24) / CGFloat(r.node.spec.canvas) * depthScale(r.depth)
        r.node.setScale(scale)
        r.node.position.y = laneY(r.depth) - r.node.groundY * scale
        r.node.zPosition = r.depth * 100
    }

    private func makeDecorNode(_ item: String) -> SKNode {
        if let url = Bundle.main.url(forResource: "decor_\(item)", withExtension: "png", subdirectory: "Den"),
           let img = UIImage(contentsOfFile: url.path) {
            let sprite = SKSpriteNode(texture: SKTexture(image: img))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            return sprite
        }
        // Placeholder until the decor art arrives.
        let emoji = ["flower_patch": "🌸", "rock": "🪨", "mushroom_ring": "🍄", "bush": "🌿", "food_bowl": "🥣",
                     "bed_cushion": "🛏️", "lantern": "🏮", "bench": "🪑", "small_tree": "🌳", "pond": "💧"][item] ?? "🎁"
        let label = SKLabelNode(text: emoji)
        label.fontSize = 170
        label.verticalAlignmentMode = .bottom
        return label
    }

    // MARK: Sky and ground

    func setTime(_ t: TimeOfDay) {
        guard t != timeOfDay || skyNode.texture == nil else { return }
        let wasSleepy = timeOfDay.isSleepy
        timeOfDay = t
        drawSky()
        drawGround()
        decorNodes.values.forEach(tintDecor)
        if t.isSleepy != wasSleepy {
            for r in residents { r.node.play(t.isSleepy ? .sleep : .idle, at: currentTime) }
        }
    }

    private func drawSky() {
        guard size.width > 0 else { return }
        let (top, bottom): (UIColor, UIColor) = switch timeOfDay {
        case .dawn: (UIColor(red: 0.55, green: 0.62, blue: 0.85, alpha: 1), UIColor(red: 1.0, green: 0.8, blue: 0.68, alpha: 1))
        case .day: (UIColor(red: 0.53, green: 0.78, blue: 0.96, alpha: 1), UIColor(red: 0.86, green: 0.94, blue: 0.98, alpha: 1))
        case .sunset: (UIColor(red: 0.42, green: 0.32, blue: 0.6, alpha: 1), UIColor(red: 1.0, green: 0.6, blue: 0.4, alpha: 1))
        case .night: (UIColor(red: 0.05, green: 0.06, blue: 0.18, alpha: 1), UIColor(red: 0.16, green: 0.16, blue: 0.34, alpha: 1))
        }
        let img = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 256)).image { ctx in
            let colors = [top.cgColor, bottom.cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
        }
        if let url = Bundle.main.url(forResource: "sky_\(timeOfDay.rawValue)", withExtension: "png", subdirectory: "Den")
            ?? Bundle.main.url(forResource: "sky_day", withExtension: "png", subdirectory: "Den"),
           let art = UIImage(contentsOfFile: url.path) {
            // Painted sky, tinted for dawn, sunset and night unless it has its own art.
            skyNode.texture = SKTexture(image: art)
            hasSkyArt = true
            let ownArt = url.lastPathComponent == "sky_\(timeOfDay.rawValue).png"
            skyNode.size = CGSize(width: art.size.width * artScale, height: art.size.height * artScale)
            skyNode.position = CGPoint(x: 0, y: skyCenterY)
            switch (timeOfDay, ownArt) {
            case (_, true), (.day, _): skyNode.colorBlendFactor = 0
            case (.dawn, _): skyNode.color = UIColor(red: 1, green: 0.75, blue: 0.7, alpha: 1); skyNode.colorBlendFactor = 0.3
            case (.sunset, _): skyNode.color = UIColor(red: 0.95, green: 0.5, blue: 0.45, alpha: 1); skyNode.colorBlendFactor = 0.5
            case (.night, _): skyNode.color = UIColor(red: 0.08, green: 0.08, blue: 0.25, alpha: 1); skyNode.colorBlendFactor = 0.82
            }
        } else {
            skyNode.texture = SKTexture(image: img)
            hasSkyArt = false
            skyNode.size = size
            skyNode.position = .zero
        }

        let night = timeOfDay == .night
        // The painted skies already have their sun, moon, clouds and stars.
        celestial.isHidden = hasSkyArt
        celestial.fillColor = night ? UIColor(white: 0.95, alpha: 1) : UIColor(red: 1, green: 0.85, blue: 0.35, alpha: 1)
        celestial.glowWidth = night ? 6 : 14
        let sunY: CGFloat = timeOfDay == .day ? 0.36 : 0.2
        celestial.position = CGPoint(x: size.width * (timeOfDay == .sunset ? -0.3 : 0.28), y: size.height * sunY)

        starsNode.removeAllChildren()
        if night {
            // A few extra twinkles over the painted stars (gold and starlight, like the Atlas).
            for i in 0..<(celestial.isHidden ? 14 : 40) {
                let s = SKShapeNode(circleOfRadius: CGFloat.random(in: 0.8...2))
                s.fillColor = i % 3 == 0 ? UIColor(red: 0.91, green: 0.77, blue: 0.42, alpha: 1)
                                          : UIColor(red: 1, green: 0.96, blue: 0.85, alpha: 1)
                s.strokeColor = .clear
                // Keep twinkles in the open sky, above the hills.
                let low = celestial.isHidden ? skyCenterY + 60 * artScale : 0
                s.position = CGPoint(x: .random(in: -0.5...0.5) * size.width, y: .random(in: low...max(low + 1, size.height * 0.5)))
                s.alpha = .random(in: 0.3...1)
                let p = Double.random(in: 1...3)
                s.run(.repeatForever(.sequence([.fadeAlpha(to: 0.2, duration: p), .fadeAlpha(to: 1, duration: p)])))
                starsNode.addChild(s)
            }
        }
        // Without night ground art, dim the garden instead.
        groundNode.alpha = night && groundNightImage == nil ? 0.7 : 1
    }

    private func drawGround() {
        guard size.width > 0 else { return }
        groundNode.removeAllChildren()
        do {
            let grass = SKShapeNode(rect: CGRect(x: -size.width, y: -size.height, width: size.width * 2,
                                                 height: size.height + laneY(0) + 10), cornerRadius: 0)
            // With ground art this is the deep soil under it; without, plain grass.
            grass.fillColor = groundImage == nil ? UIColor(red: 0.55, green: 0.75, blue: 0.42, alpha: 1)
                                                 : timeOfDay == .night && groundNightImage != nil
                                                    ? UIColor(red: 27 / 255, green: 31 / 255, blue: 68 / 255, alpha: 1)
                                                    : UIColor(red: 102 / 255, green: 63 / 255, blue: 40 / 255, alpha: 1)
            grass.strokeColor = .clear
            let edge = SKShapeNode(rect: CGRect(x: -size.width, y: laneY(0), width: size.width * 2, height: 10))
            edge.fillColor = UIColor(red: 0.66, green: 0.84, blue: 0.5, alpha: groundImage == nil ? 1 : 0)
            edge.strokeColor = .clear
            groundNode.addChild(grass)
            groundNode.addChild(edge)
        }
        if let img = (timeOfDay == .night ? groundNightImage : nil) ?? groundImage {
            let sprite = SKSpriteNode(texture: SKTexture(image: img))
            sprite.size = CGSize(width: img.size.width * artScale, height: img.size.height * artScale)
            sprite.position = CGPoint(x: 0, y: skyCenterY - 110 * artScale)
            groundNode.addChild(sprite)
        }
    }

    // MARK: Life

    override func update(_ time: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 0 : min(time - lastTime, 1.0 / 20))
        lastTime = time
        currentTime = time
        if Int(time) % 30 == 0 { setTime(TimeOfDay.at(Date())) }

        for i in residents.indices {
            var r = residents[i]
            r.node.update(at: time)
            defer { residents[i] = r }
            if timeOfDay.isSleepy { continue }
            if let target = r.targetX {
                let speed = size.width * 0.12 * depthScale(r.depth)
                let dir: CGFloat = target > r.node.position.x ? 1 : -1
                r.node.facing = dir
                r.node.position.x += dir * speed * dt
                if abs(target - r.node.position.x) < 4 {
                    r.targetX = nil
                    if r.node.animator.current == .fly {
                        r.nextDecision = max(r.nextDecision, time + 1) // let the flight finish and land
                    } else {
                        r.node.play(.idle, at: time)
                        r.nextDecision = time + Double.random(in: 2...6)
                    }
                }
            } else if time >= r.nextDecision, r.node.animator.current != .happy, r.node.animator.current != .fly {
                // Wander somewhere, now and then do a happy hop, and winged ones sometimes take off for a short flight.
                let roll = Double.random(in: 0...1)
                let canFly = r.node.animator.rig.clip(.fly) != nil
                if canFly, roll < 0.18 {
                    // A short flight that drifts a little way across the den and lands there.
                    r.node.play(.fly, at: time)
                    r.targetX = max(-0.4, min(0.4, r.node.position.x / size.width + CGFloat.random(in: -0.25...0.25))) * size.width
                    r.nextDecision = time + 4.8
                } else if roll < (canFly ? 0.38 : 0.2) {
                    r.node.play(.happy, at: time)
                    r.nextDecision = time + 3
                } else {
                    r.targetX = CGFloat.random(in: -0.4...0.4) * size.width
                    r.node.play(.walk, at: time)
                }
            }
        }
    }

    // MARK: Arranging decor

    /// While true, dragging a decor item moves it (left/right, and between the three rows).
    var isArranging = false {
        didSet { decorNodes.values.forEach { $0.alpha = 1 }; dragging = nil }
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

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if isArranging {
            if let (id, node) = decorHit(touch.location(in: self)) {
                dragging = (id, node)
                node.alpha = 0.8
                node.run(.scale(by: 1.08, duration: 0.1))
            }
            return
        }
        for r in residents.sorted(by: { $0.depth > $1.depth }) where r.node.hitTest(touch.location(in: r.node)) {
            r.node.play(.happy, at: currentTime)
            return
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isArranging, let d = dragging, let touch = touches.first else { return }
        let p = touch.location(in: self)
        let half = size.width * 0.45
        let depth = nearestRow(p.y)
        d.node.position = CGPoint(x: min(half, max(-half, p.x)), y: laneY(depth))
        d.node.zPosition = depth * 100 - 1
        d.node.setScale(depthScale(depth) * size.width * 0.32 / 256 * 1.08)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let d = dragging else { return }
        dragging = nil
        d.node.alpha = 1
        let x = Double(d.node.position.x / (size.width * 0.9) + 0.5)
        let depth = Double(nearestRow(d.node.position.y))
        onDecorMoved?(d.id, min(1, max(0, x)), depth)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }
}
