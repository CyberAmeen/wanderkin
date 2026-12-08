import Foundation
import XCTest
@testable import WanderkinCore

final class CoatTests: XCTestCase {
    static let coats: CoatCatalog = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/coats.json")
        return try! CoatCatalog.load(from: Data(contentsOf: url))
    }()
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testEveryCoatHasArtUnlessOriginal() {
        let creatures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Creatures")
        for (species, list) in Self.coats.species {
            for coat in list.dropFirst() {
                let body = creatures.appendingPathComponent("\(species)/coats/\(coat.id)/body.png").path
                XCTAssertTrue(FileManager.default.fileExists(atPath: body), "\(species)/\(coat.id)")
            }
        }
    }

    func testRareCoatsAreRarer() {
        var rng = SeededRandom(seed: 3)
        var counts: [String: Int] = [:]
        for _ in 0..<5_000 { counts[Self.coats.roll(species: "cat", rng: &rng)!, default: 0] += 1 }
        XCTAssertEqual(counts.count, 7)
        XCTAssertGreaterThan(counts["grey_tabby"]!, counts["calico"]! * 3)
        XCTAssertNil(Self.coats.roll(species: "owlcat", rng: &rng))
    }

    func testBaseHatchesGetACoatHybridsDont() {
        let engine = GameEngine(calendar: Calendar(identifier: .gregorian), coats: Self.coats)
        var rng = SeededRandom(seed: 8)
        var state = GameState(createdAt: now)
        state.eggs = [Egg(kind: .starter(pattern: 0), stepsRequired: 0, receivedAt: now)]
        _ = engine.hatchReadyEggs(state: &state, now: now, rng: &rng)
        let kin = state.kin[0]
        XCTAssertNotNil(Self.coats.coat(kin.coat, species: kin.species))
        XCTAssertNil(engine.devGive("owlcat", state: &state, now: now).coat)
    }
}

final class HybridCoatTests: XCTestCase {
    func testHybridTakesBodyParentsCoat() {
        let engine = GameEngine(calendar: Calendar(identifier: .gregorian), coats: CoatTests.coats, catalog: PairingTests.catalog)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var state = GameState(createdAt: now)
        var rng = SeededRandom(seed: 1)
        var cat = engine.devGive("cat", state: &state, now: now)
        var rabbit = engine.devGive("rabbit", state: &state, now: now)
        cat.coat = "calico"; rabbit.coat = "dutch"
        state.kin = [cat, rabbit]
        guard case .success(var egg) = engine.startPairing(cat.id, rabbit.id, catalog: PairingTests.catalog, state: &state, now: now)
        else { return XCTFail() }
        // Walk more with the rabbit: the baby gets the rabbit's body, and so the rabbit's coat.
        egg.stepsWithParent = [cat.id: 0, rabbit.id: 10]
        egg.steps = egg.stepsRequired
        state.eggs = [egg]
        _ = engine.hatchReadyEggs(state: &state, now: now, rng: &rng)
        let baby = state.kin.last!
        XCTAssertEqual(baby.coat, "rabbit_dutch")
        XCTAssertEqual(CoatTests.coats.coat(baby.coat, species: baby.species)?.name, "Dutch")
    }
}
