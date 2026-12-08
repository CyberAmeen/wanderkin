import Foundation

/// The collection book: every species in the game, and which ones you've discovered
/// (hatched, traded for, or otherwise owned at some point; giving one away keeps it discovered).
extension GameState {
    /// Species you have ever owned. Older saves fill this in from the animals they have.
    public var discoveredSpecies: Set<String> { Set(discovered ?? []).union(kin.map(\.species)) }

    mutating func markDiscovered(_ species: String) {
        if discovered == nil { discovered = kin.map(\.species) }
        if !(discovered ?? []).contains(species) { discovered?.append(species) }
    }
}

extension SpeciesCatalog {
    public struct BookPage: Equatable {
        public var title: String
        public var species: [SpeciesInfo]
    }

    /// Base animals, then hybrids grouped by body shape, then mythics.
    public func book() -> [BookPage] {
        var pages = [BookPage(title: "Animals", species: base.compactMap { info($0.id) })]
        for b in base {
            let hy = base.compactMap { f in f.id == b.id ? nil : hybrid(features: f.id, body: b.id) }
                .filter { h in
                    // The one-version Flying Squirrel only appears on its own body's page.
                    if case let .hybrid(_, body) = h.kind { return body == b.id } else { return false }
                }
            var seen = Set<String>()
            pages.append(BookPage(title: "\(b.name)-shaped", species: hy.filter { seen.insert($0.id).inserted }))
        }
        pages.append(BookPage(title: "Mythics", species: mythics.compactMap { info($0.id) }))
        return pages
    }

    public var totalSpecies: Int { base.count + hybridCount + mythics.count }
}
