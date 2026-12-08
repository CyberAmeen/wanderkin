import Foundation
import XCTest
@testable import WanderkinCore

final class GameEngineTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var engine = GameEngine(balance: .standard, calendar: calendar)
    var rng = SeededRandom(seed: 42)

    func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testStarterNestOffersThreeEggs() {
        XCTAssertEqual(engine.starterChoices().count, 3)
    }

    func testPickingStarterCountsFromNowNotMidnight() {
        var state = GameState(createdAt: date(8, 15))
        let egg = engine.pickStarter(pattern: 1, state: &state, now: date(8, 15))
        XCTAssertEqual(egg?.kind, .starter(pattern: 1))
        XCTAssertEqual(state.stepsCountedThrough, date(8, 15), "new players start at 0 steps")
        XCTAssertNil(engine.pickStarter(pattern: 2, state: &state, now: date(8, 16)), "only one starter")
        XCTAssertEqual(state.eggs.count, 1)
    }

    func testStarterHatchesFromStepsWalkedAfterPicking() {
        var state = GameState(createdAt: date(8, 15))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 15))
        // Steps walked after picking the egg (the app asks the phone for steps since the pick).
        let events = engine.addSteps(4_000, through: date(8, 17), state: &state, rng: &rng)
        XCTAssertEqual(state.eggs.count, 0)
        XCTAssertEqual(state.kin.count, 1)
        let kin = state.kin[0]
        XCTAssertTrue(kin.isFirstKin)
        XCTAssertEqual(state.buddyID, kin.id)
        XCTAssertTrue(GameBalance.standard.commonSpecies.contains(kin.species))
        guard case let .eggHatched(_, kinID)? = events.first else { return XCTFail("no hatch event") }
        XCTAssertEqual(kinID, kin.id)
    }

    func testEggNeedsAllItsSteps() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(engine.balance.starterEggSteps - 1, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertEqual(state.eggs.first?.stepsLeft, 1)
        XCTAssertTrue(state.kin.isEmpty)
        _ = engine.addSteps(1, through: date(8, 11), state: &state, rng: &rng)
        XCTAssertEqual(state.kin.count, 1)
    }

    func testGiftEggArrivesOnDayTwoOnlyOnce() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(2_000, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertFalse(state.giftEggGranted, "not on day one")
        let events = engine.addSteps(10, through: date(9, 8), state: &state, rng: &rng)
        XCTAssertTrue(state.giftEggGranted)
        XCTAssertEqual(state.eggs.first?.kind, .gift)
        XCTAssertTrue(events.contains { if case .giftEggArrived = $0 { return true } else { return false } })
        _ = engine.addSteps(10, through: date(10, 8), state: &state, rng: &rng)
        XCTAssertEqual(state.eggs.count, 1)
    }

    func testSecondHatchIsNotFirstKinAndKeepsBuddy() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(2_000, through: date(8, 10), state: &state, rng: &rng)
        let first = state.buddyID
        _ = engine.addSteps(0, through: date(9, 8), state: &state, rng: &rng) // gift egg
        _ = engine.addSteps(3_000, through: date(9, 12), state: &state, rng: &rng)
        XCTAssertEqual(state.kin.count, 2)
        XCTAssertFalse(state.kin[1].isFirstKin)
        XCTAssertEqual(state.buddyID, first)
    }

    func testBuddyGrowsWithSteps() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(1_500, through: date(8, 10), state: &state, rng: &rng)
        // Hatch steps don't count as steps together; the buddy starts at 0.
        XCTAssertEqual(state.buddy?.stepsTogether, 0)
        var events = engine.addSteps(9_999, through: date(8, 11), state: &state, rng: &rng)
        XCTAssertEqual(state.buddy?.stage(engine.balance), .baby)
        events = engine.addSteps(1, through: date(8, 12), state: &state, rng: &rng)
        XCTAssertEqual(events, [.grewUp(kinID: state.buddyID!, stage: .young)])
        _ = engine.addSteps(20_000, through: date(8, 13), state: &state, rng: &rng)
        XCTAssertEqual(state.buddy?.stage(engine.balance), .grown)
    }

    func testHugeStepJumpsAreCapped() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(5_000_000, through: date(8, 10), state: &state, rng: &rng)
        XCTAssertEqual(state.totalSteps, GameBalance.standard.maxStepsPerSync)
        _ = engine.addSteps(-50, through: date(8, 11), state: &state, rng: &rng)
        XCTAssertEqual(state.totalSteps, GameBalance.standard.maxStepsPerSync)
    }

    func testNamingTrimsAndLimits() {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(8, 9))
        _ = engine.addSteps(2_000, through: date(8, 10), state: &state, rng: &rng)
        let id = state.kin[0].id
        engine.name(id, "  Biscuit  ", state: &state)
        XCTAssertEqual(state.kin[0].name, "Biscuit")
        engine.name(id, "   ", state: &state)
        XCTAssertNil(state.kin[0].name)
    }

    func testStateRoundTripsThroughJSON() throws {
        var state = GameState(createdAt: date(8, 9))
        engine.pickStarter(pattern: 2, state: &state, now: date(8, 9))
        _ = engine.addSteps(700, through: date(8, 10), state: &state, rng: &rng)
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: data), state)
    }
}
