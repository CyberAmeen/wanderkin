import Foundation
import XCTest
@testable import WanderkinCore

final class WelcomeTrailTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var engine = GameEngine(balance: .standard, calendar: calendar)
    var rng = SeededRandom(seed: 7)

    func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func started() -> GameState {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        return state
    }

    func rewards(_ events: [GameEvent]) -> [String] {
        events.compactMap { if case let .welcomeReward(id) = $0 { return id } else { return nil } }
    }

    func testLadderMatchesTheDesign() {
        let t = GameBalance.standard.welcomeTrail
        XCTAssertEqual(t.map(\.steps), [100, 500, 1_000, 2_500, 5_000, 10_000])
        XCTAssertEqual(GameBalance.standard.starterEggSteps, 1_000, "starter hatches on rung 3")
    }

    func testFirstHundredStepsGiveAFlowerPatch() {
        var state = started()
        let events = engine.addSteps(100, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertEqual(rewards(events), ["w100"])
        XCTAssertEqual(state.decor?.map(\.item), ["flower_patch"])
        XCTAssertEqual(state.wallet, 100)
    }

    func testRewardsPayOnceAndWalletBonus() {
        var state = started()
        _ = engine.addSteps(600, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertEqual(state.wallet, 600 + 500)
        let again = engine.addSteps(10, through: date(8, 11), state: &state, rng: &rng)
        XCTAssertTrue(rewards(again).isEmpty)
        XCTAssertEqual(state.wallet, 610 + 500)
        XCTAssertEqual(state.decor?.count, 1)
    }

    func testStarterHatchesAtOneThousand() {
        var state = started()
        _ = engine.addSteps(999, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertTrue(state.kin.isEmpty)
        let events = engine.addSteps(1, through: date(8, 11), state: &state, rng: &rng)
        XCTAssertEqual(state.kin.count, 1)
        XCTAssertEqual(rewards(events), ["w1000"])
    }

    func testFiveThousandGivesLanternAndTrailblazerStamp() {
        var state = started()
        _ = engine.addSteps(5_000, through: date(8, 12), state: &state, rng: &rng)
        XCTAssertEqual(state.decor?.map(\.item), ["flower_patch", "bed_cushion", "lantern"])
        XCTAssertEqual(state.stamps, ["trailblazer"])
        XCTAssertEqual(state.welcomeClaimed?.count, 5)
    }

    func testTenThousandBringsTheGiftEggEarlyButNeverTwice() {
        var state = started()
        let events = engine.addSteps(10_000, through: date(8, 18), state: &state, rng: &rng)
        XCTAssertTrue(state.giftEggGranted)
        XCTAssertEqual(state.eggs.filter { $0.kind == .gift }.count, 1)
        XCTAssertTrue(events.contains { if case .giftEggArrived = $0 { return true } else { return false } })
        _ = engine.addSteps(10, through: date(9, 9), state: &state, rng: &rng) // day two
        XCTAssertEqual(state.eggs.filter { $0.kind == .gift }.count, 1)
    }

    func testPartyBonusDoesNotCount() {
        var state = started()
        _ = engine.addSteps(90, through: date(8, 10), partySize: 6, state: &state, rng: &rng)
        XCTAssertNil(state.welcomeClaimed?.first, "90 walked steps (180 with bonus) is not 100")
    }

    func testNoTrailBeforeTheStarterEgg() {
        var state = GameState(createdAt: date(8, 9))
        _ = engine.addSteps(20_000, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertNil(state.welcomeClaimed)
        XCTAssertNil(state.decor)
    }

    func testProgressListsEveryRung() {
        var state = started()
        _ = engine.addSteps(600, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertEqual(engine.welcomeProgress(state).map(\.done), [true, true, false, false, false, false])
    }
}
