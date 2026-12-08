import Foundation
import XCTest
@testable import WanderkinCore

final class ExpeditionTests: XCTestCase {
    let decor: DecorCatalog = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/decor.json")
        return try! DecorCatalog.load(from: url)
    }()
    let engine = GameEngine()
    let rules = ExpeditionBalance()

    /// A player with a buddy fox and a second animal (a cat).
    func twoKin() -> (GameState, buddy: UUID, other: UUID) {
        var state = GameState(createdAt: Date())
        let fox = engine.devGive("fox", state: &state, now: Date())
        let cat = engine.devGive("cat", state: &state, now: Date())
        return (state, fox.id, cat.id)
    }

    func send(_ id: UUID, _ l: TripLength, _ state: inout GameState) -> Result<Expedition, GameEngine.ExpeditionError> {
        engine.sendOnExpedition(id, length: l, rules: rules, state: &state, now: Date())
    }

    func testTripTravelsAsFarAsYouWalkAndReturns() {
        var (state, _, cat) = twoKin()
        var rng = SeededRandom(seed: 3)
        guard case .success(let trip) = send(cat, .short, &state) else { return XCTFail() }
        _ = engine.addSteps(1_500, through: Date(), state: &state, rng: &rng)
        XCTAssertEqual(state.expeditions?.first?.steps, 1_500)
        let events = engine.addSteps(1_000, through: Date(), state: &state, rng: &rng)
        XCTAssertTrue(events.contains(.expeditionReturned(tripID: trip.id)))
        XCTAssertEqual(state.expeditions?.first?.steps, 2_000, "progress stops at the goal")
        // Walking more doesn't announce it twice.
        XCTAssertFalse(engine.addSteps(100, through: Date(), state: &state, rng: &rng)
            .contains(.expeditionReturned(tripID: trip.id)))
    }

    func testCollectingPaysBonusAndFreesTheKin() {
        var (state, _, cat) = twoKin()
        var rng = SeededRandom(seed: 4)
        guard case .success(let trip) = send(cat, .long, &state) else { return XCTFail() }
        XCTAssertNil(engine.collectExpedition(trip.id, decor: decor, rules: rules, state: &state, rng: &rng),
                     "can't open a trip that isn't back")
        _ = engine.addSteps(15_000, through: Date(), state: &state, rng: &rng)
        let wallet = state.wallet ?? 0
        let find = engine.collectExpedition(trip.id, decor: decor, rules: rules, state: &state, rng: &rng)
        XCTAssertEqual(find?.bonusSteps, rules.bonus(.long))
        XCTAssertEqual(state.wallet, wallet + rules.bonus(.long))
        if let d = find?.decor { XCTAssertTrue(state.decor?.contains(d) ?? false) }
        XCTAssertTrue(state.expeditions?.isEmpty ?? false)
        XCTAssertFalse(engine.awayKin(state).contains(cat))
    }

    func testShortTripsOnlyFindCheapDecor() {
        var rng = SeededRandom(seed: 9)
        var found = 0
        for _ in 0..<200 {
            var (state, _, cat) = twoKin()
            guard case .success(let trip) = send(cat, .short, &state) else { return XCTFail() }
            _ = engine.addSteps(2_000, through: Date(), state: &state, rng: &rng)
            if let d = engine.collectExpedition(trip.id, decor: decor, rules: rules, state: &state, rng: &rng)?.decor {
                found += 1
                XCTAssertLessThanOrEqual(decor.item(d.item)!.price, rules.maxDecorPrice(.short))
            }
        }
        XCTAssertGreaterThan(found, 5)
        XCTAssertLessThan(found, 80)
    }

    func testRules() {
        var (state, fox, cat) = twoKin()
        XCTAssertEqual(send(fox, .short, &state).failure, .isBuddy)
        XCTAssertEqual(send(UUID(), .short, &state).failure, .notOwned)
        _ = send(cat, .short, &state)
        XCTAssertEqual(send(cat, .short, &state).failure, .alreadyAway)
        // An animal that's away can't be the buddy or pair.
        engine.setBuddy(cat, state: &state)
        XCTAssertEqual(state.buddyID, fox)
        XCTAssertEqual(engine.startPairing(fox, cat, catalog: PairingTests.catalog, state: &state, now: Date()).failure, .away)
        // Trip limit.
        for s in ["rabbit", "crow", "owl"] { _ = engine.devGive(s, state: &state, now: Date()) }
        let others = state.kin.map(\.id).filter { $0 != fox && $0 != cat }
        XCTAssertNotNil(try? send(others[0], .short, &state).get())
        XCTAssertNotNil(try? send(others[1], .short, &state).get())
        XCTAssertEqual(send(others[2], .short, &state).failure, .tooManyTrips)
    }

    func testOldSavesWithoutTripsStillLoad() throws {
        var state = GameState(createdAt: Date(timeIntervalSince1970: 0))
        state.expeditions = nil
        let data = try JSONEncoder().encode(state)
        XCTAssertNil(try JSONDecoder().decode(GameState.self, from: data).expeditions)
    }
}
