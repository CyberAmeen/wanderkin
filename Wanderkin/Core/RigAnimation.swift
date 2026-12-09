import Foundation

/// Where one part is in a given frame, relative to its rest position.
public struct PartTransform: Equatable {
    /// Degrees, counter-clockwise. For a right-facing animal, + swings a leg forward.
    public var angle: Double = 0
    /// Canvas pixels, y up.
    public var dx: Double = 0
    public var dy: Double = 0
    public var sx: Double = 1
    public var sy: Double = 1
    /// 0 = invisible, 1 = fully shown.
    public var alpha: Double = 1

    public static let rest = PartTransform()

    func value(_ prop: Channel.Prop) -> Double {
        switch prop {
        case .angle: return angle
        case .dx: return dx
        case .dy: return dy
        case .sx: return sx
        case .sy: return sy
        case .alpha: return alpha
        }
    }

    mutating func set(_ prop: Channel.Prop, _ v: Double) {
        switch prop {
        case .angle: angle = v
        case .dx: dx = v
        case .dy: dy = v
        case .sx: sx = v
        case .sy: sy = v
        case .alpha: alpha = v
        }
    }

    static func lerp(_ a: PartTransform, _ b: PartTransform, _ f: Double) -> PartTransform {
        func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * f }
        return PartTransform(angle: l(a.angle, b.angle), dx: l(a.dx, b.dx), dy: l(a.dy, b.dy),
                             sx: l(a.sx, b.sx), sy: l(a.sy, b.sy), alpha: l(a.alpha, b.alpha))
    }
}

/// A whole-creature frame: one transform per part plus the root (used for hops).
public struct Pose: Equatable {
    public var parts: [Part: PartTransform] = [:]
    public var root = PartTransform()

    public subscript(part: Part) -> PartTransform { parts[part] ?? .rest }

    public static func lerp(_ a: Pose, _ b: Pose, _ f: Double) -> Pose {
        var out = Pose()
        let keys = Set(a.parts.keys).union(b.parts.keys)
        for k in keys { out.parts[k] = PartTransform.lerp(a[k], b[k], f) }
        out.root = PartTransform.lerp(a.root, b.root, f)
        return out
    }
}

public enum Waves {
    public static func value(_ wave: Channel.Wave, u: Double) -> Double {
        switch wave {
        case .const: return 1
        case .sin: return Foundation.sin(2 * .pi * u)
        case .abssin: return abs(Foundation.sin(2 * .pi * u))
        case .hop: return Foundation.sin(.pi * (u - u.rounded(.down)))
        case .twitch:
            let f = u - u.rounded(.down), w = 0.12
            return f < w ? Foundation.sin(.pi * f / w) : 0
        case .blink:
            let f = u - u.rounded(.down)
            return f < 0.05 ? 1 : 0
        case .flight:
            // One flight over one period: rise (first 25%), hold, come down (last 25%). 0 before and after.
            let f = min(max(u, 0), 1)
            let e = f < 0.25 ? f / 0.25 : f > 0.75 ? (1 - f) / 0.25 : 1
            return e * e * (3 - 2 * e)
        }
    }
}

extension AnimationClip {
    /// The pose this clip produces `t` seconds after it started.
    /// Channels on the same part and property add together. A channel with a `base`
    /// starts from zero; one without starts from the rest value (1 for scales, 0 otherwise).
    public func pose(at t: Double, metrics: [String: Double]) -> Pose {
        var pose = Pose()
        var touched = Set<String>()
        for c in channels {
            let k = c.scale.flatMap { metrics[$0] } ?? 1
            let period = c.period ?? 1
            let u = period > 0 ? t / period + (c.phase ?? 0) : 0
            let key = "\(c.part).\(c.prop.rawValue)"
            let ampScale = metrics["amp:" + key] ?? 1
            let v = ((c.base ?? 0) + (c.amp ?? 0) * ampScale * Waves.value(c.wave, u: u)) * k
            let part: Part? = c.part == "root" ? nil : Part(c.part)
            var tr = part.map { pose[$0] } ?? pose.root
            let start: Double
            if touched.contains(key) { start = tr.value(c.prop) }
            else if c.base != nil { start = 0 }
            else { start = PartTransform.rest.value(c.prop) }
            touched.insert(key)
            tr.set(c.prop, start + v)
            if let part { pose.parts[part] = tr } else { pose.root = tr }
        }
        return pose
    }
}

/// Plays clips over time and blends smoothly between them.
/// Pure logic (no SpriteKit) so it can be unit-tested.
public final class Animator {
    public let rig: RigDefinition
    public let metrics: [String: Double]
    public private(set) var current: AnimationName = .idle
    /// The looping clip to go back to after a one-shot (like happy) ends.
    public private(set) var resumeLoop: AnimationName = .idle
    private var startTime: Double = 0
    private var fromPose = Pose()
    private var lastPose = Pose()
    /// Called when the animator switches clip on its own (a one-shot finished).
    public var onAutoChange: ((AnimationName) -> Void)?

    public init(rig: RigDefinition, metrics: [String: Double]) {
        self.rig = rig
        self.metrics = metrics
        lastPose = withRest(Pose())
    }

    /// Adds parts whose rest pose isn't the default (hidden eyes_closed) when a clip doesn't move them.
    private func withRest(_ pose: Pose) -> Pose {
        var p = pose
        for name in (rig.restAlpha ?? [:]).keys {
            let part = Part(name)
            if p.parts[part] == nil { p.parts[part] = rig.rest(part) }
        }
        return p
    }

    public func play(_ name: AnimationName, at time: Double) {
        guard let clip = rig.clip(name) else { return }
        if name == current, clip.loop { return }
        if clip.loop { resumeLoop = name }
        fromPose = lastPose
        current = name
        startTime = time
    }

    public func pose(at time: Double) -> Pose {
        guard let clip = rig.clip(current) else { return lastPose }
        let t = max(0, time - startTime)
        if !clip.loop, let d = clip.duration, t >= d {
            let next = resumeLoop
            play(next, at: time)
            onAutoChange?(next)
            return pose(at: time)
        }
        var p = withRest(clip.pose(at: t, metrics: metrics(for: current)))
        if clip.blendIn > 0, t < clip.blendIn {
            let f = t / clip.blendIn
            p = Pose.lerp(fromPose, p, f * f * (3 - 2 * f)) // smoothstep
        }
        lastPose = p
        return p
    }

    public var activeEffects: [String] { rig.clip(current)?.effects ?? [] }

    /// Per-animal tuning can target one animation: "happy:tail.angle" overrides "tail.angle" during happy.
    public func metrics(for clip: AnimationName) -> [String: Double] {
        let prefix = "amp:\(clip.rawValue):"
        var m = metrics
        for (k, v) in metrics where k.hasPrefix(prefix) { m["amp:" + k.dropFirst(prefix.count)] = v }
        return m
    }
}
