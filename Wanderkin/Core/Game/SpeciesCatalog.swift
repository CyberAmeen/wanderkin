import Foundation

public enum Rarity: String, Codable, CaseIterable, Comparable {
    case common, uncommon, rare, superRare, mythic

    public static func < (a: Rarity, b: Rarity) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    public var title: String {
        switch self {
        case .common: return "Common"
        case .uncommon: return "Uncommon"
        case .rare: return "Rare"
        case .superRare: return "Super rare"
        case .mythic: return "Mythic"
        }
    }
}

/// What a species is, for any id: a base animal, a hybrid (with its two parents), or a mythic.
public struct SpeciesInfo: Equatable {
    public enum Kind: Equatable {
        case base
        /// `features` lends its markings, `body` gives the shape (the last word of the name).
        case hybrid(features: String, body: String)
        case mythic(recipe: [String])
    }
    public var id: String
    public var name: String
    public var rarity: Rarity
    public var kind: Kind
    /// True when the name was generated, not hand-named (no art yet either).
    public var isPlaceholder: Bool
    public var note: String?
}

/// The whole roster, read from Data/species.json.
public struct SpeciesCatalog: Codable {
    public struct Base: Codable { public var id, name: String; public var rarity: Rarity; public var prefix, suffix: String }
    public struct Hybrid: Codable {
        public var id, name, features, body: String
        public var note: String?
        public var onlyVersion: Bool?
    }
    public struct Mythic: Codable { public var id, name, type: String; public var recipe: [String] }

    public var base: [Base]
    public var hybrids: [Hybrid]
    public var mythics: [Mythic]
    /// Art folder for an unnamed hybrid, keyed "features>body".
    public var hybridArt: [String: String]?

    public func artFolder(features: String, body: String) -> String? { hybridArt?["\(features)>\(body)"] }

    public static func load(from url: URL) throws -> SpeciesCatalog {
        try JSONDecoder().decode(SpeciesCatalog.self, from: Data(contentsOf: url))
    }

    public func baseAnimal(_ id: String) -> Base? { base.first { $0.id == id } }
    public func isBase(_ id: String) -> Bool { baseAnimal(id) != nil }

    /// The hybrid made from these two base animals with `body` leading.
    public func hybrid(features: String, body: String) -> SpeciesInfo? {
        guard let f = baseAnimal(features), let b = baseAnimal(body), f.id != b.id else { return nil }
        let rarity = max(f.rarity, b.rarity)
        if let h = hybrids.first(where: { $0.features == f.id && $0.body == b.id }) {
            return SpeciesInfo(id: h.id, name: h.name, rarity: rarity, kind: .hybrid(features: f.id, body: b.id),
                               isPlaceholder: false, note: h.note)
        }
        // A one-version hybrid (Flying Squirrel) hatches whichever parent leads.
        if let h = hybrids.first(where: { $0.onlyVersion == true && Set([$0.features, $0.body]) == Set([f.id, b.id]) }) {
            return SpeciesInfo(id: h.id, name: h.name, rarity: rarity, kind: .hybrid(features: h.features, body: h.body),
                               isPlaceholder: false, note: h.note)
        }
        let name = f.prefix + b.suffix
        return SpeciesInfo(id: name.lowercased(), name: name, rarity: rarity,
                           kind: .hybrid(features: f.id, body: b.id), isPlaceholder: true, note: nil)
    }

    /// Look up any species id (base, hybrid incl. generated ones, or mythic).
    public func info(_ id: String) -> SpeciesInfo? {
        if let b = baseAnimal(id) {
            return SpeciesInfo(id: b.id, name: b.name, rarity: b.rarity, kind: .base, isPlaceholder: false, note: nil)
        }
        if let m = mythics.first(where: { $0.id == id }) {
            return SpeciesInfo(id: m.id, name: m.name, rarity: .mythic, kind: .mythic(recipe: m.recipe),
                               isPlaceholder: false, note: m.type == "cryptid" ? "Cryptid" : "Myth")
        }
        if let h = hybrids.first(where: { $0.id == id }) { return hybrid(features: h.features, body: h.body) }
        for f in base { for b in base where f.id != b.id {
            if let h = hybrid(features: f.id, body: b.id), h.id == id { return h }
        } }
        return nil
    }

    public var hybridCount: Int { base.count * (base.count - 1) - hybrids.filter { $0.onlyVersion == true }.count }
}

/// What pairing two Wanderkin would make.
public enum PairingOutcome: Equatable {
    /// Two base animals: one of two hybrids, depending on who you walk with more.
    case hybrid(ifALeads: SpeciesInfo, ifBLeads: SpeciesInfo)
    /// Two hybrids that form a secret recipe.
    case mythic(SpeciesInfo)
    case notAllowed(reason: String)
}

extension SpeciesCatalog {
    public func pairingOutcome(_ a: String, _ b: String) -> PairingOutcome {
        if a == b { return .notAllowed(reason: "Pair two different kinds of animal.") }
        if isBase(a) && isBase(b) {
            // The parent you walk with more leads: its shape becomes the body.
            guard let aLeads = hybrid(features: b, body: a), let bLeads = hybrid(features: a, body: b) else {
                return .notAllowed(reason: "Unknown animal.")
            }
            return .hybrid(ifALeads: aLeads, ifBLeads: bLeads)
        }
        if let m = mythics.first(where: { Set($0.recipe) == Set([a, b]) }), let info = info(m.id) {
            return .mythic(info)
        }
        if isBase(a) != isBase(b) { return .notAllowed(reason: "Hybrids can't pair with base animals.") }
        return .notAllowed(reason: "Hybrids can't pair with each other... unless they know a secret recipe.")
    }
}
