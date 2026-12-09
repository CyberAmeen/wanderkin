import Foundation

/// Every tunable number for the step loop in one place.
/// PLACEHOLDER VALUES: the design doc doesn't set these yet; they're starting points to tune by feel.
public struct GameBalance: Codable, Equatable {
    /// Steps a starter egg needs. Low on purpose so every new player hatches on day one
    /// (Welcome Trail rung 3, Amin Dec 8 2026; steps count from 0 at install).
    public var starterEggSteps: Int = 1_000
    /// First-day reward ladder (see WelcomeTrail.swift). Tune thresholds here.
    public var welcomeTrail: [WelcomeRung] = GameBalance.defaultWelcomeTrail
    /// Steps the day-two gift egg needs.
    public var giftEggSteps: Int = 3_000
    /// Steps walked together (as the walking buddy) to reach each stage.
    public var youngAtSteps: Int = 10_000
    public var grownAtSteps: Int = 30_000
    /// Species a starter or gift egg can hatch (the launch commons).
    public var commonSpecies: [String] = ["fox", "raccoon", "rabbit", "squirrel", "cat", "crow"]
    /// Ignore step jumps bigger than this in one sync (clock changes, bad data). The server will own this later.
    public var maxStepsPerSync: Int = 100_000

    /// While one of a pairing egg's parents is your walking buddy, its steps count this many times.
    /// (Design doc: "walking with both parents hatches a hybrid egg faster".)
    public var parentWalkMultiplier: Int = 2

    /// Steps a pairing egg needs, by the rarity of what it will hatch.
    public func pairingEggSteps(_ rarity: Rarity) -> Int {
        switch rarity {
        case .common: return 5_000
        case .uncommon: return 8_000
        case .rare: return 12_000
        case .superRare: return 20_000
        case .mythic: return 30_000
        }
    }

    public var morphOdds = MorphOdds()

    /// Daily walking streak reward (DailyTrail.swift).
    public var dailyTrail = DailyTrailBalance()

    /// Walking parties (Amin, Dec 8 2026): +20% per extra member, up to 6 members (double),
    /// on step currency, expedition progress and find chances only; covers the first 15,000 steps a day.
    public var partyBonusPerMember: Double = 0.2
    public var maxPartySize: Int = 6
    public var partyDailyCap: Int = 15_000

    public func partyMultiplier(_ size: Int) -> Double {
        1 + partyBonusPerMember * Double(min(max(size, 1), maxPartySize) - 1)
    }

    public init() {}
    public static let standard = GameBalance()
}
