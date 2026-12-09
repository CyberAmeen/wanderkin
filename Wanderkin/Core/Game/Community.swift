import Foundation

/// Community firsts and the Great Migration (design doc "Proposed specs" §3, flags `firsts` and `migration`).

/// Who hatched a species version first, worldwide. Keys look like "fox_normal", "fox_shadow".
public struct WorldFirst: Codable, Equatable {
    public var name: String
    public var at: Date
    public init(name: String, at: Date) { self.name = name; self.at = at }

    public static func key(species: String, morph: Morph?) -> String { "\(species)_\(morph?.rawValue ?? "normal")" }

    /// "fox_shadow" -> ("fox", .shadow)
    public static func parse(_ key: String) -> (species: String, morph: Morph?)? {
        guard let cut = key.lastIndex(of: "_") else { return nil }
        let species = String(key[..<cut]), version = String(key[key.index(after: cut)...])
        if version == "normal" { return (species, nil) }
        guard let m = Morph(rawValue: version) else { return nil }
        return (species, m)
    }
}

/// One month's shared walking goal, set from the server's live config.
public struct Migration: Codable, Equatable {
    /// UTC month it runs in, "2026-12" (the server counts by the same month).
    public var month: String
    public var title: String
    public var blurb: String
    public var goalKm: Double
    /// Walk at least this much during the month to share the reward.
    public var minKm: Double?
    /// Den decor everyone who took part gets when the goal is reached.
    public var rewardDecor: String?

    /// Distance per step for the shared total (an average stride).
    public static let kmPerStep = 0.00075

    public static func month(of date: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let d = c.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", d.year ?? 2026, d.month ?? 1)
    }

    public var minimumKm: Double { minKm ?? 20 }
}

/// Where a Migration stands, as the server reports it.
public struct MigrationStatus: Codable, Equatable {
    public var month: String
    public var totalSteps: Int
    public var mySteps: Int
    public var fetchedAt: Date

    public init(month: String, totalSteps: Int, mySteps: Int, fetchedAt: Date) {
        self.month = month; self.totalSteps = totalSteps; self.mySteps = mySteps; self.fetchedAt = fetchedAt
    }

    public var totalKm: Double { Double(totalSteps) * Migration.kmPerStep }
    public var myKm: Double { Double(mySteps) * Migration.kmPerStep }

    public func progress(_ m: Migration) -> Double { min(1, totalKm / max(1, m.goalKm)) }
    public func goalReached(_ m: Migration) -> Bool { totalKm >= m.goalKm }
    public func earnedReward(_ m: Migration) -> Bool { goalReached(m) && myKm >= m.minimumKm }
}

extension LiveConfig {
    /// The Migration running this month, if the server set one up.
    public func migration(at date: Date) -> Migration? {
        let month = Migration.month(of: date)
        return migrations?.first { $0.month == month }
    }
}

extension GameEngine {
    /// Give the Migration reward once: a free piece of decor in the den.
    @discardableResult
    public func claimMigrationReward(_ m: Migration, status: MigrationStatus, state: inout GameState) -> PlacedDecor? {
        guard status.month == m.month, status.earnedReward(m), let item = m.rewardDecor,
              !(state.claimedMigrations ?? []).contains(m.month) else { return nil }
        state.claimedMigrations = (state.claimedMigrations ?? []) + [m.month]
        let placed = PlacedDecor(id: UUID(), item: item, x: 0.5, depth: 0.6)
        state.decor = (state.decor ?? []) + [placed]
        return placed
    }
}
