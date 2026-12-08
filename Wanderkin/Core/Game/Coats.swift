import Foundation

/// Real-world coat colours (design doc "Coats"): rolled at hatch, weighted like real life.
/// Morphs sit on top: a Shadow or Cloud animal shows its morph instead of its coat.
public struct CoatCatalog: Codable, Equatable {
    public enum Tier: String, Codable { case common, rare, superRare }
    public struct Coat: Codable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var tier: Tier
    }
    public var species: [String: [Coat]]

    public init(species: [String: [Coat]]) { self.species = species }

    public static func load(from data: Data) throws -> CoatCatalog { try JSONDecoder().decode(CoatCatalog.self, from: data) }

    /// PLACEHOLDER weights: a rare coat is 1/5 as likely as a common one, super rare 1/20.
    public static func weight(_ t: Tier) -> Double {
        switch t {
        case .common: return 10
        case .rare: return 2
        case .superRare: return 0.5
        }
    }

    public func coats(for species: String) -> [Coat] { self.species[species] ?? [] }
    public func coat(_ id: String?, species: String) -> Coat? {
        guard let id else { return nil }
        if let c = coats(for: species).first(where: { $0.id == id }) { return c }
        // Hybrid coats are named "<body parent>_<that parent's coat>", e.g. "rabbit_dutch".
        for (parent, list) in self.species where id.hasPrefix(parent + "_") {
            if let c = list.first(where: { $0.id == String(id.dropFirst(parent.count + 1)) }) { return c }
        }
        return nil
    }

    /// A hybrid takes its coat from the parent that gave it its body (that parent's actual coat).
    public static func hybridCoat(bodySpecies: String, bodyParentCoat: String?) -> String? {
        bodyParentCoat.map { "\(bodySpecies)_\($0)" }
    }
    /// The first coat is the original art.
    public func isOriginal(_ id: String?, species: String) -> Bool { coats(for: species).first?.id == id }

    public func roll<R: RandomNumberGenerator>(species: String, rng: inout R) -> String? {
        let list = coats(for: species)
        guard !list.isEmpty else { return nil }
        let total = list.reduce(0) { $0 + Self.weight($1.tier) }
        var x = Double.random(in: 0..<total, using: &rng)
        for c in list {
            x -= Self.weight(c.tier)
            if x < 0 { return c.id }
        }
        return list.last?.id
    }
}
