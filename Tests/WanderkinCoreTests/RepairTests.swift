import Foundation
import XCTest
@testable import WanderkinCore

final class RepairTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testHealthySaveIsUntouched() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        state.buddyID = fox.id
        let copy = state
        XCTAssertEqual(engine.repair(&state), [])
        XCTAssertEqual(state, copy)
    }

    func testBrokenSaveIsFixed() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        state.kin.append(fox)                       // duplicate
        state.buddyID = UUID()                      // gone
        state.expeditions = [Expedition(id: UUID(), kinID: UUID(), length: .short, stepsRequired: 10, steps: 0, startedAt: now),
                             Expedition(id: UUID(), kinID: fox.id, length: .short, stepsRequired: 10, steps: 0, startedAt: now)]
        state.discovered = []
        state.wallet = -5
        let notes = engine.repair(&state)
        XCTAssertEqual(notes.count, 5)
        XCTAssertEqual(state.kin.count, 2)
        XCTAssertEqual(state.expeditions?.map(\.kinID), [fox.id])
        XCTAssertEqual(state.buddyID, cat.id, "the fox is away, so the cat walks with you")
        XCTAssertEqual(Set(state.discovered ?? []), ["fox", "cat"])
        XCTAssertEqual(state.wallet, 0)
        XCTAssertEqual(engine.repair(&state), [], "repairing twice changes nothing")
    }
}
