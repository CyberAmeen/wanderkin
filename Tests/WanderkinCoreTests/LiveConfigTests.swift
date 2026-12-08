import Foundation
import XCTest
@testable import WanderkinCore

final class LiveConfigTests: XCTestCase {
    func config() -> LiveConfig {
        let json = """
        {"version": 2, "events": [
          {"id": "owls", "title": "Night Owls", "blurb": "x", "starts": "2027-01-01T00:00:00Z",
           "ends": "2027-01-08T00:00:00Z", "eggRotation": ["owl", "bat"]},
          {"id": "plain", "title": "Plain", "blurb": "y", "starts": "2027-01-03T00:00:00Z", "ends": "2027-01-05T00:00:00Z"}
        ]}
        """
        return try! LiveConfig.load(from: Data(json.utf8))
    }
    let jan2 = ISO8601DateFormatter().date(from: "2027-01-02T12:00:00Z")!
    let feb = ISO8601DateFormatter().date(from: "2027-02-01T00:00:00Z")!

    func testBundledConfigDecodes() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/live.json")
        XCTAssertNoThrow(try LiveConfig.load(from: Data(contentsOf: url)))
    }

    func testActiveWindow() {
        XCTAssertEqual(config().activeEvents(at: jan2).map(\.id), ["owls"])
        XCTAssertTrue(config().activeEvents(at: feb).isEmpty)
    }

    func testRotationOnlyWhileActive() {
        XCTAssertEqual(config().hatchPool(at: jan2, default: ["fox"]), ["owl", "bat"])
        XCTAssertEqual(config().hatchPool(at: feb, default: ["fox"]), ["fox"])
        // A newer event without a rotation doesn't cancel the running rotation.
        let jan4 = ISO8601DateFormatter().date(from: "2027-01-04T00:00:00Z")!
        XCTAssertEqual(config().hatchPool(at: jan4, default: ["fox"]), ["owl", "bat"])
    }

    func testGiftEggsFollowTheRotationStarterEggsDont() {
        let engine = GameEngine(calendar: Calendar(identifier: .gregorian), live: config())
        var rng = SeededRandom(seed: 5)
        for kind in [Egg.Kind.gift, .starter(pattern: 0)] {
            var state = GameState(createdAt: jan2)
            state.eggs = [Egg(kind: kind, stepsRequired: 0, receivedAt: jan2)]
            _ = engine.hatchReadyEggs(state: &state, now: jan2, rng: &rng)
            let species = state.kin.first!.species
            if kind == .gift { XCTAssertTrue(["owl", "bat"].contains(species)) }
            else { XCTAssertTrue(GameBalance.standard.commonSpecies.contains(species)) }
        }
    }
}
