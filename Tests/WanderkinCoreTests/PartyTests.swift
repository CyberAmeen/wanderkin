import Foundation
import XCTest
@testable import WanderkinCore

final class PartyTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testMultiplier() {
        let b = GameBalance.standard
        XCTAssertEqual(b.partyMultiplier(1), 1)
        XCTAssertEqual(b.partyMultiplier(2), 1.2, accuracy: 1e-9)
        XCTAssertEqual(b.partyMultiplier(6), 2, accuracy: 1e-9)
        XCTAssertEqual(b.partyMultiplier(9), 2, accuracy: 1e-9, "capped at 6 members")
    }

    func testBonusGoesToWalletAndTripsNotEggsOrGrowth() {
        var state = GameState(createdAt: now)
        var rng = SeededRandom(seed: 1)
        let fox = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        state.eggs = [Egg(kind: .gift, stepsRequired: 99_999, receivedAt: now)]
        _ = engine.sendOnExpedition(cat.id, length: .long, state: &state, now: now)
        _ = engine.addSteps(1_000, through: now, partySize: 6, state: &state, rng: &rng)
        XCTAssertEqual(state.wallet, 2_000)
        XCTAssertEqual(state.expeditions?.first?.steps, 2_000)
        XCTAssertEqual(state.expeditions?.first?.walkedSteps, 1_000)
        XCTAssertEqual(state.eggs.first?.steps, 1_000)
        XCTAssertEqual(state.kin.first { $0.id == fox.id }?.stepsTogether, 1_000)
        XCTAssertEqual(state.expeditions?.first?.findBoost ?? 0, 2, accuracy: 1e-9)
    }

    func testDailyCap() {
        var state = GameState(createdAt: now)
        var rng = SeededRandom(seed: 1)
        _ = engine.addSteps(12_000, through: now, partySize: 2, state: &state, rng: &rng)
        _ = engine.addSteps(5_000, through: now, partySize: 2, state: &state, rng: &rng)
        // Only the first 15,000 steps get +20%.
        XCTAssertEqual(state.wallet, 17_000 + 3_000)
        // Next day the allowance is back.
        let tomorrow = now.addingTimeInterval(86_400)
        _ = engine.addSteps(1_000, through: tomorrow, partySize: 2, state: &state, rng: &rng)
        XCTAssertEqual(state.wallet, 20_000 + 1_200)
    }

    func testAloneEarnsNoBonus() {
        var state = GameState(createdAt: now)
        var rng = SeededRandom(seed: 1)
        _ = engine.addSteps(1_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.wallet, 1_000)
        XCTAssertNil(state.partyStepsToday)
    }
}
