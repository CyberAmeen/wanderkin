import Foundation

/// Welcome Trail (Amin, Dec 8 2026): small first-day rewards so new players feel progress right away.
/// Counts real steps walked since picking the starter egg (party bonus steps don't count), never expires,
/// and each rung pays out once per account. The server should own this later.
public enum WelcomeReward: Codable, Equatable {
    /// A free decor item placed in the den (decor.json id).
    case decor(String)
    /// Steps added to the den wallet.
    case wallet(Int)
    /// The starter egg hatches here (its own step count does it; the rung just marks the moment).
    case starterHatch
    /// A stamp shown on the First Kin card.
    case stamp(String)
    /// The day-two gift egg arrives early (never twice).
    case earlyGiftEgg
}

public struct WelcomeRung: Codable, Equatable, Identifiable {
    public var id: String
    public var steps: Int
    public var title: String
    public var rewards: [WelcomeReward]
    public init(id: String, steps: Int, title: String, rewards: [WelcomeReward]) {
        self.id = id; self.steps = steps; self.title = title; self.rewards = rewards
    }
}

public extension GameBalance {
    /// The default ladder. Thresholds are tunable through `GameBalance.welcomeTrail`.
    static let defaultWelcomeTrail: [WelcomeRung] = [
        WelcomeRung(id: "w100", steps: 100, title: "A flower patch for your den", rewards: [.decor("flower_patch")]),
        WelcomeRung(id: "w500", steps: 500, title: "+500 steps to spend", rewards: [.wallet(500)]),
        WelcomeRung(id: "w1000", steps: 1_000, title: "Your first egg hatches", rewards: [.starterHatch]),
        WelcomeRung(id: "w2500", steps: 2_500, title: "A nap cushion for your den", rewards: [.decor("bed_cushion")]),
        WelcomeRung(id: "w5000", steps: 5_000, title: "A lantern and the Trailblazer stamp",
                    rewards: [.decor("lantern"), .stamp("trailblazer")]),
        WelcomeRung(id: "w10000", steps: 10_000, title: "Your gift egg comes early", rewards: [.earlyGiftEgg]),
    ]
}

extension GameEngine {
    /// Pay out every Welcome Trail rung the player has now walked past.
    func advanceWelcomeTrail(state: inout GameState, now: Date) -> [GameEvent] {
        guard state.hasPickedStarter else { return [] }
        var events: [GameEvent] = []
        var claimed = state.welcomeClaimed ?? []
        for (i, rung) in balance.welcomeTrail.enumerated()
            where state.totalSteps >= rung.steps && !claimed.contains(rung.id) {
            claimed.append(rung.id)
            for reward in rung.rewards {
                switch reward {
                case let .decor(item):
                    // Spread the gifts across the den so they don't stack.
                    let spots: [Double] = [0.22, 0.5, 0.78, 0.35, 0.65, 0.12]
                    state.decor = (state.decor ?? []) + [PlacedDecor(id: UUID(), item: item,
                                                                     x: spots[i % spots.count], depth: 0.7)]
                case let .wallet(n):
                    state.wallet = (state.wallet ?? 0) + n
                case .starterHatch:
                    break
                case let .stamp(s):
                    if !(state.stamps ?? []).contains(s) { state.stamps = (state.stamps ?? []) + [s] }
                case .earlyGiftEgg:
                    if !state.giftEggGranted {
                        let egg = Egg(kind: .gift, stepsRequired: balance.giftEggSteps, receivedAt: now)
                        state.eggs.append(egg)
                        state.giftEggGranted = true
                        events.append(.giftEggArrived(eggID: egg.id))
                    }
                }
            }
            events.append(.welcomeReward(rungID: rung.id))
        }
        state.welcomeClaimed = claimed
        return events
    }

    /// Where the player is on the trail: each rung and whether it's been reached.
    public func welcomeProgress(_ state: GameState) -> [(rung: WelcomeRung, done: Bool)] {
        let claimed = state.welcomeClaimed ?? []
        return balance.welcomeTrail.map { ($0, claimed.contains($0.id)) }
    }
}
