import Foundation

/// The Kin Web (design doc "Proposed specs" §2, behind the `kinWeb` flag): the whole roster as a night sky.
/// Base animals are bright stars around a ring; every pair is a line between them; each hybrid sits a third of
/// the way along that line from its body parent; mythics sit inside, joined to their two recipe hybrids.
/// Coordinates are in a unit square centred on (0, 0), ring radius 1.
public struct KinWeb {
    public enum Kind: Equatable { case base, hybrid, mythic }

    public struct Star: Equatable, Identifiable {
        public var id: String
        public var name: String
        public var rarity: Rarity
        public var kind: Kind
        public var x: Double
        public var y: Double
        /// Base animals this star belongs to (one for a base, its two parents for a hybrid, none for a mythic).
        public var parents: [String]
    }

    public struct Line: Equatable {
        public enum Kind: Equatable { case pair, recipe }
        public var a: String
        public var b: String
        public var kind: Kind
    }

    public var stars: [Star]
    public var lines: [Line]
    private var index: [String: Int]

    public func star(_ id: String) -> Star? { index[id].map { stars[$0] } }

    public init(catalog: SpeciesCatalog) {
        var stars: [Star] = []
        var lines: [Line] = []
        // Rarest last so the ring reads common -> super rare clockwise from the top.
        let ring = catalog.base.enumerated().sorted { ($0.element.rarity, $0.offset) < ($1.element.rarity, $1.offset) }.map(\.element)
        var pos: [String: (Double, Double)] = [:]
        for (i, b) in ring.enumerated() {
            let a = Double(i) / Double(ring.count) * 2 * .pi - .pi / 2
            pos[b.id] = (cos(a), sin(a))
            stars.append(Star(id: b.id, name: b.name, rarity: b.rarity, kind: .base, x: cos(a), y: sin(a), parents: [b.id]))
        }
        var seen = Set<String>()
        for (i, f) in ring.enumerated() {
            for b in ring[(i + 1)...] { lines.append(Line(a: f.id, b: b.id, kind: .pair)) }
            for b in ring where b.id != f.id {
                guard let h = catalog.hybrid(features: f.id, body: b.id), !seen.contains(h.id),
                      case let .hybrid(features, body) = h.kind,
                      let pf = pos[features], let pb = pos[body] else { continue }
                seen.insert(h.id)
                stars.append(Star(id: h.id, name: h.name, rarity: h.rarity, kind: .hybrid,
                                  x: pb.0 + (pf.0 - pb.0) / 3, y: pb.1 + (pf.1 - pb.1) / 3, parents: [features, body]))
            }
        }
        var idx = Dictionary(uniqueKeysWithValues: stars.enumerated().map { ($0.element.id, $0.offset) })
        for m in catalog.mythics {
            let parts = m.recipe.compactMap { idx[$0].map { stars[$0] } }
            guard parts.count == 2 else { continue }
            // Pull the midpoint of its two recipe hybrids into the inner circle.
            let mx = (parts[0].x + parts[1].x) / 2, my = (parts[0].y + parts[1].y) / 2
            let len = max(0.001, (mx * mx + my * my).squareRoot())
            let r = min(0.42, len * 0.55)
            idx[m.id] = stars.count
            stars.append(Star(id: m.id, name: m.name, rarity: .mythic, kind: .mythic, x: mx / len * r, y: my / len * r, parents: []))
            for p in parts { lines.append(Line(a: p.id, b: m.id, kind: .recipe)) }
        }
        self.stars = stars
        self.lines = lines
        self.index = idx
    }

    /// What the player has found, for drawing.
    public struct Progress: Equatable {
        public var discovered: Set<String>
        public var owned: [String: Int]
        public var morphs: [String: Set<Morph>]
        public var total: Int

        public var found: Int { discovered.count }
    }

    public func progress(_ state: GameState) -> Progress {
        var owned: [String: Int] = [:]
        var morphs: [String: Set<Morph>] = [:]
        for k in state.kin {
            owned[k.species, default: 0] += 1
            if let m = k.morph { morphs[k.species, default: []].insert(m) }
        }
        let known = Set(stars.map(\.id))
        let discovered = Set((state.discovered ?? []) + state.kin.map(\.species)).intersection(known)
        return Progress(discovered: discovered, owned: owned, morphs: morphs, total: stars.count)
    }

    /// The star nearest to a point (unit coordinates), if one is within `radius`.
    public func nearest(x: Double, y: Double, radius: Double) -> Star? {
        var best: (Star, Double)?
        for s in stars {
            let d = (s.x - x) * (s.x - x) + (s.y - y) * (s.y - y)
            if d <= radius * radius, d < (best?.1 ?? .infinity) { best = (s, d) }
        }
        return best?.0
    }
}
