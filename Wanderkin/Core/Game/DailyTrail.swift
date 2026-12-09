import Foundation

/// The Daily Trail: a free daily reward for walking, not for paying (and not just for opening the app).
/// Walk `goal` steps today, open the app, claim a few hundred steps for the den shop. Claiming on back-to-back
/// days builds a streak; a 7-day cycle of growing rewards, with a big payout on day 7.
/// Gentle by design: every 7th day earns a Rest Day (hold at most one), and a single missed day uses it
/// instead of breaking the streak. Placeholder numbers, tune by feel.
public struct DailyTrailBalance: Codable, Equatable {
    public var goal: Int = 2_000
    /// Reward for day 1...7 of each cycle (wallet steps).
    public var rewards: [Int] = [100, 150, 200, 250, 300, 400, 750]
    /// Extra one-off payouts when the streak reaches these lengths.
    public var milestones: [Int: Int] = [30: 2_000, 100: 5_000, 365: 15_000]
    public var maxRests: Int = 1
    public init() {}

    public func reward(forStreakDay day: Int) -> Int {
        guard day > 0, !rewards.isEmpty else { return 0 }
        return rewards[(day - 1) % rewards.count] + (milestones[day] ?? 0)
    }
}

public struct DailyTrail: Codable, Equatable {
    /// Current streak length (days claimed in a row, rest days bridging gaps).
    public var streak: Int = 0
    public var best: Int = 0
    /// Day key (yyyy-MM-dd, local) of the last claim.
    public var lastClaimDay: String?
    public var rests: Int = 0
    public var totalClaims: Int = 0
    public init() {}
}

public enum DailyTrailStatus: Equatable {
    /// Still walking toward today's goal. `streakAtRisk` = claiming today is needed to keep the streak.
    case walking(stepsLeft: Int, reward: Int, streakAtRisk: Bool)
    /// Goal met, reward waiting to be claimed.
    case ready(reward: Int)
    /// Already claimed today; `tomorrow` is the next reward.
    case claimed(tomorrow: Int)
}

public enum DayKey {
    public static func of(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Whole days from day key `a` to the day of `date` (0 = same day), nil if `a` doesn't parse.
    public static func daysBetween(_ a: String, and date: Date, calendar: Calendar = .current) -> Int? {
        let p = a.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let start = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return nil }
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day
    }
}

extension GameEngine {
    /// The streak a claim today would continue from (0 if it's broken), and whether a rest day gets used.
    func trailContinuation(_ t: DailyTrail, now: Date, calendar: Calendar) -> (streak: Int, usesRest: Bool) {
        guard let last = t.lastClaimDay, let gap = DayKey.daysBetween(last, and: now, calendar: calendar) else { return (0, false) }
        switch gap {
        case ...1: return (t.streak, false)
        case 2 where t.rests > 0: return (t.streak, true)
        default: return (0, false)
        }
    }

    public func dailyTrailStatus(stepsToday: Int, state: GameState, now: Date, calendar: Calendar = .current) -> DailyTrailStatus {
        let t = state.dailyTrail ?? DailyTrail()
        let rules = balance.dailyTrail
        if t.lastClaimDay == DayKey.of(now, calendar: calendar) {
            return .claimed(tomorrow: rules.reward(forStreakDay: t.streak + 1))
        }
        let (base, _) = trailContinuation(t, now: now, calendar: calendar)
        let reward = rules.reward(forStreakDay: base + 1)
        if stepsToday >= rules.goal { return .ready(reward: reward) }
        return .walking(stepsLeft: rules.goal - stepsToday, reward: reward, streakAtRisk: base > 0)
    }

    /// Claim today's reward. Returns the steps added to the wallet, or nil if not ready (or already claimed).
    @discardableResult
    public func claimDailyTrail(stepsToday: Int, state: inout GameState, now: Date, calendar: Calendar = .current) -> Int? {
        guard case let .ready(reward) = dailyTrailStatus(stepsToday: stepsToday, state: state, now: now, calendar: calendar) else { return nil }
        var t = state.dailyTrail ?? DailyTrail()
        let (base, usesRest) = trailContinuation(t, now: now, calendar: calendar)
        if usesRest { t.rests -= 1 }
        t.streak = base + 1
        t.best = max(t.best, t.streak)
        t.lastClaimDay = DayKey.of(now, calendar: calendar)
        t.totalClaims += 1
        if t.streak % 7 == 0 { t.rests = min(balance.dailyTrail.maxRests, t.rests + 1) }
        state.dailyTrail = t
        state.wallet = (state.wallet ?? 0) + reward
        return reward
    }

    /// The streak as the player sees it right now (0 once it can no longer be saved).
    public func visibleStreak(_ state: GameState, now: Date, calendar: Calendar = .current) -> Int {
        guard let t = state.dailyTrail else { return 0 }
        if t.lastClaimDay == DayKey.of(now, calendar: calendar) { return t.streak }
        return trailContinuation(t, now: now, calendar: calendar).streak
    }
}
