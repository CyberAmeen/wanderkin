import Foundation

/// Berry Rain, the first mini-game: your walking buddy runs back and forth under falling berries, nuts and
/// honey and catches them in a basket. Walking powers it: every 500 steps you've walked today adds a second
/// to the round (20 s with no steps, up to 60 s). The first rounds each day fill the den pantry with treats;
/// after that it's just for fun and high scores. Nothing bad ever falls: a pinecone only resets your combo.
///
/// Rewards are treats only (never wallet steps, never rarity or hatching), so walking stays the engine.
/// PLACEHOLDER numbers (Dec 13 2026), tune by feel.
public struct BerryRainBalance: Codable, Equatable {
    public var baseSeconds = 20
    public var stepsPerSecond = 500
    public var maxSeconds = 60
    /// Rounds a day that pay out treats.
    public var rewardedRoundsPerDay = 3
    /// Points per treat, and at most this many treats a round.
    public var pointsPerTreat = 15
    public var maxTreatsPerRound = 5
    /// A caught golden starfruit becomes a real starfruit treat, at most this many a day.
    public var starfruitPerDay = 1
    public init() {}

    public func roundSeconds(stepsToday: Int) -> Int {
        min(maxSeconds, baseSeconds + max(0, stepsToday) / max(1, stepsPerSecond))
    }
}

/// Things that fall. Points and how often they appear (weights out of the total).
public enum BerryDrop: String, CaseIterable, Codable {
    case berry, acorn, honey, starfruit, heart, pinecone

    public var points: Int {
        switch self {
        case .berry: return 1
        case .acorn: return 2
        case .honey: return 3
        case .starfruit: return 10
        case .heart: return 0
        case .pinecone: return 0
        }
    }

    public var weight: Double {
        switch self {
        case .berry: return 50
        case .acorn: return 22
        case .honey: return 10
        case .starfruit: return 1.5
        case .heart: return 3
        case .pinecone: return 14
        }
    }

    /// The pantry treat a catch of this kind turns into (nil: points only).
    public var treat: DenTreat? {
        switch self {
        case .berry: return .berries
        case .acorn: return .acorns
        case .honey: return .honey
        case .starfruit: return .starfruit
        case .heart, .pinecone: return nil
        }
    }

    public static func random<R: RandomNumberGenerator>(using rng: inout R) -> BerryDrop {
        let total = allCases.reduce(0) { $0 + $1.weight }
        var pick = Double.random(in: 0..<total, using: &rng)
        for d in allCases {
            pick -= d.weight
            if pick < 0 { return d }
        }
        return .berry
    }
}

/// Scoring inside a round: each catch in a row raises the combo; a pinecone resets it.
public struct BerryRainScore: Equatable {
    public private(set) var points = 0
    public private(set) var combo = 0
    public private(set) var bestCombo = 0
    public private(set) var caught: [BerryDrop: Int] = [:]
    public init() {}

    /// Combo multiplier: x1, then x2 from 10 in a row, x3 from 25.
    public var multiplier: Int { combo >= 25 ? 3 : combo >= 10 ? 2 : 1 }

    /// Returns the points this catch added.
    @discardableResult
    public mutating func catchDrop(_ d: BerryDrop) -> Int {
        caught[d, default: 0] += 1
        if d == .pinecone { combo = 0; return 0 }
        combo += 1
        bestCombo = max(bestCombo, combo)
        let add = d.points * multiplier
        points += add
        return add
    }

    /// A good drop hit the ground: the combo cools off by half (a miss never costs points).
    public mutating func missed(_ d: BerryDrop) {
        if d != .pinecone { combo /= 2 }
    }
}

public struct BerryRainRecord: Codable, Equatable {
    public var day: String = ""
    public var rewardedRounds = 0
    public var starfruitToday = 0
    public var roundsPlayed = 0
    public init() {}
}

public struct BerryRainReward: Equatable {
    public var treats: [DenTreat: Int]
    public var newBest: Bool
    /// False once today's rewarded rounds are used up.
    public var rewarded: Bool
    public var roundsLeftToday: Int
}

extension GameEngine {
    /// Rewarded rounds left today.
    public func berryRoundsLeft(state: GameState, now: Date, rules: BerryRainBalance = .init()) -> Int {
        let r = state.berryRain ?? BerryRainRecord()
        let used = r.day == DayKey.of(now, calendar: calendar) ? r.rewardedRounds : 0
        return max(0, rules.rewardedRoundsPerDay - used)
    }

    /// Finish a round: turn the score into pantry treats (first rounds of the day only) and keep the best score.
    @discardableResult
    public func finishBerryRain(_ score: BerryRainScore, state: inout GameState, now: Date,
                                rules: BerryRainBalance = .init()) -> BerryRainReward {
        let today = DayKey.of(now, calendar: calendar)
        var rec = state.berryRain ?? BerryRainRecord()
        if rec.day != today { rec = BerryRainRecord(); rec.day = today }
        rec.roundsPlayed += 1

        var passport = state.passport ?? PassportRecord()
        let newBest = score.points > passport.berryBest
        if newBest { passport.berryBest = score.points }
        state.passport = passport

        var treats: [DenTreat: Int] = [:]
        let rewarded = rec.rewardedRounds < rules.rewardedRoundsPerDay
        if rewarded {
            rec.rewardedRounds += 1
            // Treats follow what you caught: one per `pointsPerTreat` points, picked from the caught kinds.
            let n = min(rules.maxTreatsPerRound, score.points / max(1, rules.pointsPerTreat))
            let pool = [BerryDrop.honey, .acorn, .berry].filter { (score.caught[$0] ?? 0) > 0 }
            for i in 0..<n {
                guard !pool.isEmpty, let t = pool[i % pool.count].treat else { break }
                treats[t, default: 0] += 1
            }
            if (score.caught[.starfruit] ?? 0) > 0, rec.starfruitToday < rules.starfruitPerDay {
                rec.starfruitToday += 1
                treats[.starfruit, default: 0] += 1
            }
            if !treats.isEmpty {
                var supplies = state.supplies ?? DenSupplies()
                for (t, c) in treats { supplies.treats[t, default: 0] += c }
                state.supplies = supplies
            }
        }
        state.berryRain = rec
        return BerryRainReward(treats: treats, newBest: newBest, rewarded: rewarded,
                               roundsLeftToday: max(0, rules.rewardedRoundsPerDay - rec.rewardedRounds))
    }
}
