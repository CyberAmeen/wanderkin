import Foundation

/// A body part name, e.g. "head" or "near_front_leg". Matches the PNG file names and JSON keys.
/// Each rig (small four-legged, bird, ...) lists its own parts, so this is an open set of names.
public struct Part: RawRepresentable, Hashable, Codable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ name: String) { self.rawValue = name }
    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
    public var description: String { rawValue }

    // Shared names
    public static let body = Part("body"), head = Part("head"), tail = Part("tail")
    public static let eyesClosed = Part("eyes_closed")
    // small_quad
    public static let ears = Part("ears")
    public static let nearFrontLeg = Part("near_front_leg"), farFrontLeg = Part("far_front_leg")
    public static let nearBackLeg = Part("near_back_leg"), farBackLeg = Part("far_back_leg")
    // bird
    public static let crest = Part("crest")
    public static let nearWing = Part("near_wing"), farWing = Part("far_wing")
    public static let nearLeg = Part("near_leg"), farLeg = Part("far_leg")
}

/// The four shared animations every Wanderkin has.
public enum AnimationName: String, CaseIterable, Codable, Hashable {
    case idle, walk, happy, sleep
    /// Winged animals only (bird rig): take off, flap, land. Rigs without it simply never fly.
    case fly
    /// Living den (both rigs): lifted by the player, squirming, being petted, eating, shaking off water,
    /// sitting and begging. Procedural clips on the existing parts, so no new creature art.
    case held, wriggle, bliss, eat, shake, sit, beg

    /// The den clips every rig has.
    public static let den: [AnimationName] = [.held, .wriggle, .bliss, .eat, .shake, .sit, .beg]

    /// The clips every rig must have.
    public static let core: [AnimationName] = [.idle, .walk, .happy, .sleep]
}

/// One animal: which rig it uses and where each part pivots on its 1024×1024 canvas.
/// Loaded from `Creatures/<name>/creature.json`.
public struct CreatureSpec: Codable, Equatable {
    public var name: String
    public var displayName: String
    public var rig: String
    public var canvas: Double
    /// Pixels from the top of a leg (its pivot) to the bottom of the paw.
    public var legLength: Double
    /// Pivot points in canvas pixels, origin top-left, y down (like the art files).
    public var pivots: [String: [Double]]

    public func pivot(_ part: Part) -> (x: Double, y: Double)? {
        guard let p = pivots[part.rawValue], p.count == 2 else { return nil }
        return (p[0], p[1])
    }

    /// Per-animal motion tweaks: "<part>.<prop>" -> multiplier on that channel's swing (amp),
    /// e.g. {"near_front_leg.angle": 0.5} for a sea turtle's small flipper strokes.
    public var tuning: [String: Double]?

    public var metrics: [String: Double] {
        var m = ["legLength": legLength]
        for (key, value) in tuning ?? [:] { m["amp:" + key] = value }
        return m
    }
}

/// A shared body-type rig (small four-legged, bird, ...). Loaded from `Rigs/<id>.json`.
public struct RigDefinition: Codable, Equatable {
    public var id: String
    /// Back to front. Parts not listed are not drawn.
    public var drawOrder: [Part]
    /// Each part's parent part; `nil` means it hangs off the creature root.
    public var parents: [String: String?]
    public var animations: [String: AnimationClip]
    /// The parts that touch the ground; used to find where the feet are.
    public var legs: [Part]
    /// Parts an animal may leave out (e.g. eyes_closed before its art exists).
    public var optionalParts: [Part]?
    /// Parts hidden unless an animation shows them (alpha at rest).
    public var restAlpha: [String: Double]?

    public func isOptional(_ part: Part) -> Bool { optionalParts?.contains(part) ?? false }

    /// The resting transform for a part (only alpha can differ from the default).
    public func rest(_ part: Part) -> PartTransform {
        var t = PartTransform.rest
        if let a = restAlpha?[part.rawValue] { t.alpha = a }
        return t
    }

    public func parent(of part: Part) -> Part? {
        guard let entry = parents[part.rawValue], let name = entry else { return nil }
        return Part(name)
    }

    /// Parts ordered so every parent comes before its children.
    public var buildOrder: [Part] {
        var result: [Part] = []
        func visit(_ p: Part) {
            if result.contains(p) { return }
            if let parent = parent(of: p) { visit(parent) }
            result.append(p)
        }
        drawOrder.forEach(visit)
        return result
    }

    public func clip(_ name: AnimationName) -> AnimationClip? { animations[name.rawValue] }
}

public struct AnimationClip: Codable, Equatable {
    public var loop: Bool
    /// Seconds to blend from the previous pose into this one.
    public var blendIn: Double
    /// Only for one-shot clips (`loop == false`): how long it plays before returning.
    public var duration: Double?
    public var effects: [String]?
    public var channels: [Channel]
}

/// One moving value: `base + amp * wave(t / period + phase)`, times a creature metric if `scale` is set.
public struct Channel: Codable, Equatable {
    public enum Prop: String, Codable { case angle, dx, dy, sx, sy, alpha }
    public enum Wave: String, Codable { case const, sin, abssin, hop, twitch, blink, flight }

    /// A `Part` raw value, or "root" for the whole creature.
    public var part: String
    public var prop: Prop
    public var base: Double?
    public var amp: Double?
    public var wave: Wave
    public var period: Double?
    public var phase: Double?
    public var scale: String?
}
