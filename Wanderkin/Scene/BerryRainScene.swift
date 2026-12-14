import SpriteKit
import UIKit

/// Berry Rain (Dec 13 2026): your buddy runs along the ground under falling treats. Drag anywhere to steer.
/// Scoring rules live in Core (BerryRainScore); this scene only spawns, moves and catches.
/// Treats are emoji placeholders, like the den's treat basket, until the hand-inked props are drawn.
final class BerryRainScene: SKScene {
    var onScore: ((BerryRainScore, _ added: Int, _ drop: BerryDrop) -> Void)?
    var onTick: ((Int) -> Void)?
    var onFinish: ((BerryRainScore) -> Void)?

    private let kin: Wanderkin
    private let roundSeconds: Int
    private var creature: CreatureNode?
    private var score = BerryRainScore()
    private var targetX: CGFloat?
    private var lastTime: TimeInterval = 0
    private var startTime: TimeInterval?
    private var nextSpawn: TimeInterval = 0
    private var lastWholeSecond = -1
    private var finished = false
    private var rng = SystemRandomNumberGenerator()
    private var creatureScale: CGFloat = 0.2

    private var groundLine: CGFloat { max(70, size.height * 0.12) }

    init(size: CGSize, kin: Wanderkin, roundSeconds: Int) {
        self.kin = kin
        self.roundSeconds = roundSeconds
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        view.allowsTransparency = true
        if creature == nil { addBuddy() }
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layout()
    }

    private func addBuddy() {
        let art = CreatureLibrary.artSpecies(for: kin.species) ?? "fox"
        guard let spec = try? CreatureLibrary.loadSpec(art),
              let rig = try? CreatureLibrary.loadRig(spec.rig),
              let textures = try? CreatureLibrary.textures(for: spec, rig: rig, morph: kin.morph,
                                                           coat: CreatureLibrary.usableCoat(kin.coat, species: kin.species, art: art))
        else { return }
        let node = CreatureNode(spec: spec, rig: rig, textures: textures)
        if kin.morph == .starlit { node.addStarFreckles(seed: kin.starSeed ?? 1, constellation: kin.constellation) }
        node.tintEyes(morph: kin.morph, carried: kin.carried)
        node.zPosition = 10
        addChild(node)
        creature = node
        node.play(.idle, at: 0)
    }

    private func layout() {
        guard let creature, size.width > 0 else { return }
        let canvas = CGFloat(creature.spec.canvas)
        creatureScale = min(size.width * 0.36, 200) / canvas
        creature.setScale(creatureScale)
        creature.position.y = groundLine - creature.groundY * creatureScale
        if creature.position.x == 0 { creature.position.x = size.width / 2 }
    }

    // MARK: Steering

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        targetX = touches.first?.location(in: self).x
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        targetX = touches.first?.location(in: self).x
    }

    // MARK: Loop

    override func update(_ time: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 0 : min(time - lastTime, 1.0 / 20))
        lastTime = time
        guard let creature else { return }
        creature.update(at: time)
        if startTime == nil { startTime = time; nextSpawn = time + 0.6 }
        let elapsed = time - (startTime ?? time)
        let remaining = max(0, Double(roundSeconds) - elapsed)

        if !finished {
            let whole = Int(remaining.rounded(.up))
            if whole != lastWholeSecond { lastWholeSecond = whole; onTick?(whole) }
            if remaining <= 0 { finish(at: time); return }
            moveBuddy(creature, dt: dt, time: time)
            if time >= nextSpawn {
                spawn(progress: elapsed / Double(roundSeconds))
                // Faster rain as the round goes on.
                nextSpawn = time + max(0.32, 0.75 - 0.4 * elapsed / Double(roundSeconds))
            }
            catchAndMiss(creature, time: time)
        }
    }

    private func moveBuddy(_ creature: CreatureNode, dt: CGFloat, time: TimeInterval) {
        guard let target = targetX else { return }
        let dx = target - creature.position.x
        let speed = size.width * 1.4
        if abs(dx) < 6 {
            if creature.animator.current == .walk { creature.play(.idle, at: time) }
            return
        }
        let step = min(abs(dx), speed * dt)
        creature.position.x += step * (dx > 0 ? 1 : -1)
        creature.position.x = min(max(creature.position.x, 30), size.width - 30)
        creature.turn(to: dx > 0 ? 1 : -1)
        if creature.animator.current != .walk && creature.animator.current != .happy { creature.play(.walk, at: time) }
    }

    private func spawn(progress: Double) {
        let drop = BerryDrop.random(using: &rng)
        let node = Self.node(for: drop)
        node.name = drop.rawValue
        node.position = CGPoint(x: CGFloat.random(in: 30...(max(31, size.width - 30)), using: &rng), y: size.height + 30)
        node.zPosition = 20
        addChild(node)
        let fall = Double(size.height) / (240 + 200 * progress) * Double.random(in: 0.85...1.15, using: &rng)
        node.run(.moveTo(y: groundLine - 10, duration: fall), withKey: "fall")
        node.run(.repeatForever(.sequence([.rotate(byAngle: 0.25, duration: 0.4), .rotate(byAngle: -0.25, duration: 0.4)])))
    }

    /// The basket: a band around the buddy's body.
    private func catchAndMiss(_ creature: CreatureNode, time: TimeInterval) {
        let halfWidth = max(44, CGFloat(creature.spec.canvas) * creatureScale * 0.28)
        let bandBottom = groundLine
        let bandTop = groundLine + CGFloat(creature.spec.canvas) * creatureScale * 0.45
        for node in children where node.name != nil && node !== creature {
            guard let drop = BerryDrop(rawValue: node.name ?? "") else { continue }
            let p = node.position
            if abs(p.x - creature.position.x) < halfWidth && p.y < bandTop && p.y > bandBottom {
                node.name = nil
                node.removeAllActions()
                let added = score.catchDrop(drop)
                onScore?(score, added, drop)
                react(to: drop, added: added, at: p, creature: creature, time: time)
                node.run(.sequence([.group([.scale(to: 0.2, duration: 0.15), .fadeOut(withDuration: 0.15)]), .removeFromParent()]))
            } else if node.action(forKey: "fall") == nil {
                node.name = nil
                score.missed(drop)
                node.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
            }
        }
    }

    private func react(to drop: BerryDrop, added: Int, at p: CGPoint, creature: CreatureNode, time: TimeInterval) {
        switch drop {
        case .pinecone:
            creature.bounce(-0.12)
            creature.emote(.huff)
        case .starfruit:
            creature.play(.happy, at: time)
            creature.emote(.star)
        case .heart:
            creature.emote(.heart)
        default:
            creature.bounce(0.05)
        }
        guard added > 0 else { return }
        let label = SKLabelNode(text: "+\(added)")
        label.fontName = "Nunito-Black"
        label.fontSize = added >= 10 ? 30 : 22
        label.fontColor = UIColor(red: 0.99, green: 0.85, blue: 0.4, alpha: 1)
        label.position = CGPoint(x: p.x, y: p.y + 20)
        label.zPosition = 30
        addChild(label)
        label.run(.sequence([.group([.moveBy(x: 0, y: 50, duration: 0.6), .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
    }

    private func finish(at time: TimeInterval) {
        finished = true
        onTick?(0)
        for node in children where node.name != nil && node !== creature { node.removeFromParent() }
        creature?.play(.happy, at: time)
        onFinish?(score)
    }

    // MARK: Drop art (placeholders)

    static func node(for drop: BerryDrop) -> SKNode {
        if drop == .pinecone {
            // Drawn in code: a little brown cone.
            let cone = SKShapeNode(ellipseOf: CGSize(width: 24, height: 32))
            cone.fillColor = UIColor(red: 0.55, green: 0.36, blue: 0.2, alpha: 1)
            cone.strokeColor = UIColor(red: 0.3, green: 0.18, blue: 0.1, alpha: 1)
            cone.lineWidth = 3
            for i in 0..<3 {
                let line = SKShapeNode(rectOf: CGSize(width: 18, height: 2.5))
                line.fillColor = cone.strokeColor
                line.strokeColor = .clear
                line.position = CGPoint(x: 0, y: CGFloat(i - 1) * 8)
                cone.addChild(line)
            }
            return cone
        }
        let label = SKLabelNode(text: emoji(drop))
        label.fontSize = drop == .starfruit ? 40 : 34
        label.verticalAlignmentMode = .center
        if drop == .starfruit {
            let glow = SKShapeNode(circleOfRadius: 24)
            glow.fillColor = UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 0.35)
            glow.strokeColor = .clear
            glow.zPosition = -1
            label.addChild(glow)
        }
        return label
    }

    static func emoji(_ drop: BerryDrop) -> String {
        switch drop {
        case .berry: return "🫐"
        case .acorn: return "🌰"
        case .honey: return "🍯"
        case .starfruit: return "⭐️"
        case .heart: return "💗"
        case .pinecone: return ""
        }
    }
}
