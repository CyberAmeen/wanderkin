import Foundation

/// Kin Families: the 332-species Book split into sets you can actually finish, each with rewards along
/// the way. Every base animal heads a family (itself plus every hybrid it's part of, both versions), and a
/// handful of themed sets cut across families. Sets are collection goals only: they never change how an
/// animal plays, hatches or trades (Wanderkin has no type system).
///
/// Progress counts species ever discovered, so trading one away never takes progress back.
/// PLACEHOLDER rewards (Dec 13 2026), tune by feel.
public struct KinSet: Equatable, Identifiable {
    public enum Kind: Equatable { case family(base: String), themed }
    public var id: String
    public var title: String
    public var blurb: String
    public var kind: Kind
    public var members: [String]
}

public enum SetTier: String, Codable, CaseIterable, Comparable {
    case bronze, silver, gold

    public static func < (a: SetTier, b: SetTier) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    public var title: String { rawValue.capitalized }
}

public struct FamiliesBalance: Codable, Equatable {
    /// Members needed for each tier of a family (gold = every member).
    public var bronzeAt = 5
    public var silverAt = 15
    public func familyReward(_ t: SetTier) -> Int { [.bronze: 300, .silver: 1_000, .gold: 5_000][t]! }
    /// Themed sets only have gold.
    public var themedReward = 1_500
    public init() {}
}

public struct SetProgress: Equatable {
    public var set: KinSet
    public var found: [String]
    /// Tiers reached, and which of those are already claimed.
    public var reached: [SetTier]
    public var claimed: [SetTier]

    public var unclaimed: [SetTier] { reached.filter { !claimed.contains($0) } }
    public var isComplete: Bool { found.count == set.members.count }
}

extension SpeciesCatalog {
    /// Every set: the 18 families, then the themed sets (members that aren't in the catalog are left out).
    public func kinSets() -> [KinSet] {
        var out: [KinSet] = []
        for b in base {
            var members = [b.id]
            for other in base where other.id != b.id {
                for h in [hybrid(features: other.id, body: b.id), hybrid(features: b.id, body: other.id)] {
                    if let h, !members.contains(h.id) { members.append(h.id) }
                }
            }
            out.append(KinSet(id: "family_\(b.id)", title: "\(b.name) family",
                              blurb: "The \(b.name.lowercased()) and every hybrid it's part of.",
                              kind: .family(base: b.id), members: members))
        }
        for t in Self.themedSets {
            let members = t.members.filter { info($0) != nil }
            if members.count >= 3 { out.append(KinSet(id: t.id, title: t.title, blurb: t.blurb, kind: .themed, members: members)) }
        }
        return out
    }

    /// Hand-picked sets that cut across families. Ids must match species.json.
    static let themedSets: [(id: String, title: String, blurb: String, members: [String])] = [
        ("set_legends", "Legends", "Every mythic and cryptid of the launch.",
         ["phoenix", "kitsune", "griffin", "dragon", "thunderbird", "mothman", "nessie", "ahuizotl"]),
        ("set_nightshift", "Night Shift", "Up when everyone else is asleep.",
         ["owl", "bat", "batowl", "owlcat", "crowcat", "mothman"]),
        ("set_waterfolk", "Water Folk", "Happiest with wet paws.",
         ["otter", "axolotl", "seaturtle", "racotter", "shellotl", "batlotl", "nessie"]),
        ("set_skyriders", "Sky Riders", "Wings, all of them.",
         ["crow", "owl", "bat", "eagle", "eaglecrow", "batowl", "flyingsquirrel", "thunderbird"]),
        ("set_foxes", "Foxes Everywhere", "Every kind of fox, real and not.",
         ["fox", "emberfox", "snowfox", "foxcoon", "coonfox", "foxcat", "catfox", "kitsune"]),
        ("set_armoured", "Spikes and Scales", "Built like a tiny fortress.",
         ["hedgehog", "pangolin", "seaturtle", "scalehog", "shellhog", "hedgebun", "dragon"]),
        ("set_recipe", "Secret Ingredients", "Every hybrid that's part of a mythic recipe.",
         ["emberfox", "owlcat", "snowfox", "eaglepard", "batlotl", "scalehog", "eaglecrow", "batowl", "crowcat",
          "bearcoon", "racotter", "shellotl"]),
    ]
}

public struct FamiliesRecord: Codable, Equatable {
    /// "<set id>:<tier>" for every claimed tier.
    public var claimed: [String] = []
    public init() {}
}

extension GameEngine {
    public func setProgress(_ set: KinSet, state: GameState, rules: FamiliesBalance = .init()) -> SetProgress {
        let have = state.discoveredSpecies
        let found = set.members.filter { have.contains($0) }
        var reached: [SetTier] = []
        switch set.kind {
        case .family:
            if found.count >= min(rules.bronzeAt, set.members.count) { reached.append(.bronze) }
            if found.count >= min(rules.silverAt, set.members.count) { reached.append(.silver) }
            if found.count == set.members.count { reached.append(.gold) }
        case .themed:
            if found.count == set.members.count { reached.append(.gold) }
        }
        let claimed = SetTier.allCases.filter { (state.families?.claimed ?? []).contains("\(set.id):\($0.rawValue)") }
        return SetProgress(set: set, found: found, reached: reached, claimed: claimed)
    }

    /// Claim every reached, unclaimed tier of a set. Returns the wallet steps added (0 if nothing to claim).
    @discardableResult
    public func claimSet(_ set: KinSet, state: inout GameState, rules: FamiliesBalance = .init()) -> Int {
        let p = setProgress(set, state: state, rules: rules)
        var rec = state.families ?? FamiliesRecord()
        var total = 0
        for t in p.unclaimed {
            rec.claimed.append("\(set.id):\(t.rawValue)")
            switch set.kind {
            case .family: total += rules.familyReward(t)
            case .themed: total += rules.themedReward
            }
        }
        guard total > 0 else { return 0 }
        state.families = rec
        state.wallet = (state.wallet ?? 0) + total
        return total
    }

    /// Sets completed (gold reached), for the Passport.
    public func completedSets(_ state: GameState, catalog: SpeciesCatalog) -> Int {
        catalog.kinSets().filter { setProgress($0, state: state).isComplete }.count
    }
}
