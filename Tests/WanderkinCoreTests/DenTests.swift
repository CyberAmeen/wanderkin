import Foundation
import XCTest
@testable import WanderkinCore

final class DenTests: XCTestCase {
    let catalog: DecorCatalog = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/decor.json")
        return try! DecorCatalog.load(from: url)
    }()
    let engine = GameEngine()
    var rng = SeededRandom(seed: 1)

    func testWalkedStepsFillTheWallet() {
        var state = GameState(createdAt: Date())
        _ = engine.addSteps(1_234, through: Date(), state: &state, rng: &rng)
        XCTAssertEqual(state.wallet, 1_234)
    }

    func testBuyingSpendsSteps() {
        var state = GameState(createdAt: Date())
        _ = engine.addSteps(1_200, through: Date(), state: &state, rng: &rng)
        guard case .success(let placed) = engine.buy("bush", catalog: catalog, state: &state, x: 0.4, depth: 0.5)
        else { return XCTFail() }
        XCTAssertEqual(state.wallet, 200)
        XCTAssertEqual(state.decor?.first, placed)
        XCTAssertEqual(engine.buy("pond", catalog: catalog, state: &state, x: 0.5, depth: 0.5).failure,
                       .notEnoughSteps(missing: 5_800))
        XCTAssertEqual(engine.buy("castle", catalog: catalog, state: &state, x: 0.5, depth: 0.5).failure, .unknownItem)
    }

    func testMovingDecorStaysInsideTheDen() {
        var state = GameState(createdAt: Date())
        _ = engine.addSteps(600, through: Date(), state: &state, rng: &rng)
        guard case .success(let placed) = engine.buy("rock", catalog: catalog, state: &state, x: 0.5, depth: 0.5)
        else { return XCTFail() }
        engine.moveDecor(placed.id, x: 1.7, state: &state)
        XCTAssertEqual(state.decor?.first?.x, 1)
    }

    func testTimeOfDay() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        func at(_ h: Int, _ m: Int = 0) -> TimeOfDay {
            TimeOfDay.at(cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: h, minute: m))!, calendar: cal)
        }
        XCTAssertEqual(at(6), .dawn)
        XCTAssertEqual(at(12), .day)
        XCTAssertEqual(at(18), .sunset)
        XCTAssertEqual(at(23), .night)
        XCTAssertEqual(at(2), .night)
        XCTAssertTrue(at(1).isSleepy)
    }
}

extension Result {
    var failure: Failure? { if case let .failure(e) = self { return e } else { return nil } }
}

final class DecorMoveTests: XCTestCase {
    func testMoveChangesRowToo() {
        let engine = GameEngine()
        var state = GameState(createdAt: Date())
        state.decor = [PlacedDecor(id: UUID(), item: "rock", x: 0.5, depth: 0)]
        let id = state.decor![0].id
        engine.moveDecor(id, x: 0.2, depth: 0.9, state: &state)
        XCTAssertEqual(state.decor?[0].x, 0.2)
        XCTAssertEqual(state.decor?[0].depth, 0.9)
    }
}
