import Foundation

/// Every body part a rig can have. Raw values match the PNG file names
/// (e.g. `near_front_leg.png`) and the keys in the JSON files.
public enum Part: String, CaseIterable, Codable, Hashable {
    case body, head, ears, tail
    case eyesClosed = "eyes_closed"
    case nearFrontLeg = "near_front_leg"
    case farFrontLeg = "far_front_leg"
    case nearBackLeg = "near_back_leg"
    case farBackLeg = "far_back_leg"
}

/// The four shared animations every Wanderkin has.
public enum AnimationName: String, CaseIterable, Codable, Hashable {
    case idle, walk, happy, sleep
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

    public var metrics: [String: Double] { ["legLength": legLength] }
}

/// A shared body-type rig (small four-legged, bird, ...). Loaded from `Rigs/<id>.json`.
public struct RigDefinition: Codable, Equatable {
    public var id: String
    /// Back to front. Parts not listed are not drawn.
    public var drawOrder: [Part]
    /// Each part's parent part; `nil` means it hangs off the creature root.
    public var parents: [String: String?]
    public var animations: [String: AnimationClip]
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
        return Part(rawValue: name)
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
    public enum Wave: String, Codable { case const, sin, abssin, hop, twitch, blink }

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
