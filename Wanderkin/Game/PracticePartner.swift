import Foundation

/// A pretend trading partner that runs on the phone, so the trade window can be tried before the
/// server exists. It follows the same session rules a real player would. Replaced by Firebase later.
struct PracticePartner {
    let name: String

    static let names = ["Juniper", "Moss", "Wren", "Pip", "Sorrel", "Bramble"]

    /// What it brings to the table: one or two random animals that have art.
    static func makeOffer(coats: CoatCatalog?) -> [Wanderkin] {
        let catalog = CreatureLibrary.catalog
        var pool = catalog.base.map(\.id).filter { CreatureLibrary.hasArt($0) }
        pool += (catalog.hybridArt ?? [:]).keys.compactMap { key -> String? in
            let p = key.split(separator: ">").map(String.init)
            return catalog.hybrid(features: p[0], body: p[1])?.id
        }
        pool += catalog.hybrids.map(\.id).filter { CreatureLibrary.hasArt($0) }
        var rng = SystemRandomNumberGenerator()
        return (0..<Int.random(in: 1...2)).compactMap { _ in
            guard let species = pool.randomElement() else { return nil }
            var k = Wanderkin(species: species, name: nil, hatchedAt: Date().addingTimeInterval(-Double.random(in: 86_400...3_000_000)),
                              isFirstKin: false, stepsTogether: Int.random(in: 0...40_000), fromEgg: .gift)
            k.coat = coats?.roll(species: species, rng: &rng)
            if Int.random(in: 0..<12) == 0 { k.morph = Bool.random() ? .shadow : .cloud }
            k.history = [KinHistoryEntry(kind: .hatched, date: k.hatchedAt, wanderer: names.randomElement()!)]
            return k
        }
    }

    /// Rough value so the partner can judge a fair deal: rarer and morphed animals are worth more.
    static func value(_ kin: [Wanderkin]) -> Double {
        kin.reduce(0) { total, k in
            let r = CreatureLibrary.catalog.info(k.species)?.rarity ?? .common
            let base: Double = switch r {
            case .common: 1
            case .uncommon: 2
            case .rare: 4
            case .superRare: 8
            case .mythic: 20
            }
            return total + base * (k.morph == nil ? 1 : 5)
        }
    }

    /// How the partner reacts to the current offers.
    func react(to s: TradeSession) -> (message: TradeMessage.Preset?, confirms: Bool) {
        if s.mine.isEmpty { return (.thinking, false) }
        let give = Self.value(s.mine), get = Self.value(s.theirs)
        if give >= get * 0.8 { return (give > get * 1.5 ? .wow : .deal, true) }
        return (.noThanks, false)
    }
}
