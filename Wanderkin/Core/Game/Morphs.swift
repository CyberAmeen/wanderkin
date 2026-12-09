import Foundation

/// Rare color morphs (design doc: "Morphs: Shadow, Cloud and Starlit").
public enum Morph: String, Codable, CaseIterable {
    /// Melanistic: all dark.
    case shadow
    /// Albino: white.
    case cloud
    /// Shadow coat with unique star freckles. Comes from Shadow + Cloud lines.
    case starlit

    public var title: String {
        switch self {
        case .shadow: return "Shadow"
        case .cloud: return "Cloud"
        case .starlit: return "Starlit Eclipse"
        }
    }
}

/// A morph a normal-looking hybrid secretly carries ("Carries Shadow").
public enum Carried: String, Codable {
    case shadow, cloud
    public var title: String { "Carries \(rawValue.capitalized)" }
}

/// A real constellation a Starlit animal's stars can form. Points are 0...1 across the body.
public struct Constellation: Equatable {
    public let name: String
    public let points: [(Double, Double)]
    public static func == (a: Constellation, b: Constellation) -> Bool { a.name == b.name }

    public static let all: [Constellation] = [
        Constellation(name: "Orion", points: [(0.2, 0.15), (0.8, 0.2), (0.42, 0.5), (0.5, 0.52), (0.58, 0.54), (0.25, 0.88), (0.75, 0.85)]),
        Constellation(name: "Big Dipper", points: [(0.05, 0.3), (0.22, 0.25), (0.38, 0.32), (0.52, 0.45), (0.58, 0.75), (0.9, 0.78), (0.95, 0.45)]),
        Constellation(name: "Cassiopeia", points: [(0.05, 0.3), (0.28, 0.75), (0.5, 0.4), (0.72, 0.8), (0.95, 0.35)]),
        Constellation(name: "Cygnus", points: [(0.5, 0.05), (0.5, 0.35), (0.5, 0.62), (0.5, 0.95), (0.12, 0.4), (0.88, 0.3)]),
        Constellation(name: "Leo", points: [(0.1, 0.55), (0.35, 0.45), (0.6, 0.5), (0.72, 0.25), (0.88, 0.15), (0.95, 0.35), (0.85, 0.6)]),
    ]

    public static func named(_ name: String?) -> Constellation? { all.first { $0.name == name } }
}

/// The genetics for one hatch, pure and seeded so it can be tested.
public struct MorphOdds: Codable, Equatable {
    /// Chance for each of Shadow and Cloud on any egg.
    public var baseChance = 0.004
    /// Extra chance per 10,000 steps walked with the species that's hatching...
    public var walkBonusPer10k = 0.002
    /// ...up to this much extra.
    public var maxWalkBonus = 0.02
    /// A carrier parent paired with a non-carrier: chance the baby shows the full morph.
    public var carrierShowsChance = 0.15
    /// Shadow-side + Cloud-side parents: chance of a Starlit Eclipse.
    public var starlitChance = 0.25
    /// A Starlit animal's stars form a named constellation this often.
    public var constellationChance = 0.1

    public init() {}
}

/// What a parent brings to a pairing.
public struct MorphTrait: Equatable {
    public var morph: Morph?
    public var carried: Carried?
    public init(morph: Morph? = nil, carried: Carried? = nil) { self.morph = morph; self.carried = carried }

    var shadowSide: Bool { morph == .shadow || morph == .starlit || carried == .shadow }
    var cloudSide: Bool { morph == .cloud || carried == .cloud }
    var full: Carried? {
        switch morph {
        case .shadow, .starlit: return .shadow
        case .cloud: return .cloud
        case nil: return nil
        }
    }
}

public struct MorphResult: Equatable {
    public var morph: Morph?
    public var carried: Carried?
    public var starSeed: UInt64?
    public var constellation: String?
}

public enum MorphRules {
    /// Morph for an egg with no parents (nest, gift, found eggs).
    /// `sky` multiplies the chances during real sky events (full moon, new moon, meteor showers, eclipses).
    public static func roll<R: RandomNumberGenerator>(stepsWithSpecies: Int, odds: MorphOdds, sky: SkyBoost = .none,
                                                      rng: inout R) -> MorphResult {
        let bonus = min(odds.maxWalkBonus, Double(stepsWithSpecies) / 10_000 * odds.walkBonusPer10k)
        let p = odds.baseChance + bonus
        let pShadow = p * sky.shadow, pCloud = p * sky.cloud
        let r = Double.random(in: 0..<1, using: &rng)
        if r < pShadow { return MorphResult(morph: .shadow) }
        if r < pShadow + pCloud { return MorphResult(morph: .cloud) }
        return MorphResult()
    }

    /// Morph for a pairing egg, from the two parents.
    public static func inherit<R: RandomNumberGenerator>(_ a: MorphTrait, _ b: MorphTrait, stepsWithSpecies: Int,
                                                         odds: MorphOdds, sky: SkyBoost = .none,
                                                         rng: inout R) -> MorphResult {
        var result: MorphResult
        let shadow = [a, b].filter(\.shadowSide).count
        let cloud = [a, b].filter(\.cloudSide).count

        if shadow >= 1 && cloud >= 1 {
            // Shadow line meets Cloud line.
            // Sky events raise it, but a carrier result always stays possible.
            if Double.random(in: 0..<1, using: &rng) < min(0.9, odds.starlitChance * sky.starlit) {
                result = MorphResult(morph: .starlit)
            } else {
                result = MorphResult(carried: Bool.random(using: &rng) ? .shadow : .cloud)
            }
        } else if shadow == 2 {
            result = MorphResult(morph: .shadow)
        } else if cloud == 2 {
            result = MorphResult(morph: .cloud)
        } else if shadow == 1 || cloud == 1 {
            let side: Carried = shadow == 1 ? .shadow : .cloud
            let parent = a.shadowSide || a.cloudSide ? a : b
            if parent.full != nil {
                // One full morph parent: the baby looks normal but carries it.
                result = MorphResult(carried: side)
            } else if Double.random(in: 0..<1, using: &rng)
                        < min(0.9, odds.carrierShowsChance * (side == .shadow ? sky.shadow : sky.cloud)) {
                result = MorphResult(morph: side == .shadow ? .shadow : .cloud)
            } else {
                result = MorphResult(carried: side)
            }
        } else {
            result = roll(stepsWithSpecies: stepsWithSpecies, odds: odds, sky: sky, rng: &rng)
        }

        if result.morph == .starlit { decorateStarlit(&result, odds: odds, rng: &rng) }
        return result
    }

    static func decorateStarlit<R: RandomNumberGenerator>(_ r: inout MorphResult, odds: MorphOdds, rng: inout R) {
        r.starSeed = rng.next()
        if Double.random(in: 0..<1, using: &rng) < odds.constellationChance {
            r.constellation = Constellation.all.randomElement(using: &rng)?.name
        }
    }
}

/// Where the freckles go on a Starlit animal: positions 0...1 inside the body's bounds,
/// fixed forever by its seed. A named constellation adds its pattern, brighter.
public enum StarPattern {
    public struct Star: Equatable {
        public var x: Double, y: Double, size: Double, bright: Bool
    }

    public static func stars(seed: UInt64, constellation: String?, count: Int = 26) -> [Star] {
        var rng = SeededRandom(seed: seed)
        var stars = (0..<count).map { _ in
            Star(x: .random(in: 0.05...0.95, using: &rng), y: .random(in: 0.05...0.95, using: &rng),
                 size: .random(in: 0.4...1.0, using: &rng), bright: false)
        }
        if let c = Constellation.named(constellation) {
            // Shrink the constellation into the middle of the body so it stays visible.
            stars += c.points.map { Star(x: 0.2 + $0.0 * 0.6, y: 0.2 + $0.1 * 0.6, size: 1.3, bright: true) }
        }
        return stars
    }
}
