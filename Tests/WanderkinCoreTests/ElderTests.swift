import Foundation
import XCTest
@testable import WanderkinCore

final class ElderTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func grownFoxes(_ n: Int, state: inout GameState) -> [UUID] {
        (0..<n).map { _ in
            var k = engine.devGive("fox", state: &state, now: now)
            k.stepsTogether = engine.balance.grownAtSteps
            state.kin[state.kin.firstIndex { $0.id == k.id }!] = k
            return k.id
        }
    }

    func testFourGrownMergeIntoOneElder() {
        var state = GameState(createdAt: now)
        let ids = grownFoxes(4, state: &state)
        state.kin[1].morph = .shadow
        XCTAssertEqual(engine.elderCandidates(state)["fox"]?.count, 4)
        // The first fox is the First Kin, so it has to be the keeper.
        XCTAssertEqual(engine.mergeIntoElder(keeper: ids[1], others: [ids[0], ids[2], ids[3]], state: &state).failure,
                       .firstKinMustBeKeeper)
        state.kin[0].isFirstKin = false
        guard case .success(let elder) = engine.mergeIntoElder(keeper: ids[1], others: [ids[0], ids[2], ids[3]], state: &state)
        else { return XCTFail() }
        XCTAssertEqual(state.kin.count, 1)
        XCTAssertEqual(elder.stage(engine.balance), .elder)
        XCTAssertEqual(elder.morph, .shadow, "the keeper's morph carries through")
        XCTAssertEqual(elder.stepsTogether, engine.balance.grownAtSteps * 4)
        XCTAssertEqual(state.buddyID, ids[1], "buddy moves to the Elder if it was used up")
        XCTAssertTrue(engine.elderCandidates(state).isEmpty)
    }

    func testRules() {
        var state = GameState(createdAt: now)
        let ids = grownFoxes(3, state: &state)
        let cat = engine.devGive("cat", state: &state, now: now)
        XCTAssertEqual(engine.mergeIntoElder(keeper: ids[0], others: [ids[1], ids[2]], state: &state).failure, .needFour)
        XCTAssertEqual(engine.mergeIntoElder(keeper: ids[0], others: [ids[1], ids[2], cat.id], state: &state).failure, .mixedSpecies)
        let baby = engine.devGive("fox", state: &state, now: now)
        XCTAssertEqual(engine.mergeIntoElder(keeper: ids[0], others: [ids[1], ids[2], baby.id], state: &state).failure, .notGrown)
        let fourth = grownFoxes(1, state: &state)[0]
        _ = engine.sendOnExpedition(fourth, length: .short, state: &state, now: now)
        XCTAssertEqual(engine.mergeIntoElder(keeper: ids[0], others: [ids[1], ids[2], fourth], state: &state).failure, .busy)
    }

    func testProgressTowardElder() {
        var state = GameState(createdAt: now)
        _ = grownFoxes(3, state: &state)
        _ = engine.devGive("fox", state: &state, now: now)          // still a baby
        _ = engine.devGive("cat", state: &state, now: now)          // only one cat: not listed
        _ = engine.devGive("crow", state: &state, now: now)
        _ = engine.devGive("crow", state: &state, now: now)
        let p = engine.elderProgress(state)
        XCTAssertEqual(p.map(\.species), ["fox", "crow"])
        XCTAssertEqual(p.first, GameEngine.ElderProgress(species: "fox", grown: 3, growing: 1))
        _ = grownFoxes(1, state: &state)
        XCTAssertFalse(engine.elderProgress(state).contains { $0.species == "fox" }, "ready groups aren't 'on the way'")
    }
}
