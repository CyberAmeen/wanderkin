import Foundation
import XCTest
@testable import WanderkinCore

final class PairingTests: XCTestCase {
    static let catalog: SpeciesCatalog = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/species.json")
        return try! SpeciesCatalog.load(from: url)
    }()
    var catalog: SpeciesCatalog { Self.catalog }
    let engine = GameEngine(balance: .standard, calendar: Calendar(identifier: .gregorian))
    var rng = SeededRandom(seed: 7)
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testAhuizotlTakesBigfootsRecipe() {
        guard case let .mythic(m) = catalog.pairingOutcome("bearcoon", "racotter") else { return XCTFail() }
        XCTAssertEqual(m.id, "ahuizotl")
        XCTAssertNil(catalog.mythics.first { $0.id == "bigfoot" })
    }

    func testHybridArtFoldersExist() {
        let creatures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Creatures")
        for (key, folder) in catalog.hybridArt ?? [:] {
            let parts = key.split(separator: ">").map(String.init)
            XCTAssertNotNil(catalog.hybrid(features: parts[0], body: parts[1]), key)
            XCTAssertTrue(FileManager.default.fileExists(atPath: creatures.appendingPathComponent("\(folder)/creature.json").path), folder)
        }
    }

    func testRosterSize() {
        XCTAssertEqual(catalog.base.count, 18)
        XCTAssertEqual(catalog.mythics.count, 8) // Ahuizotl replaced Bigfoot (saved for the primate update)
        // 18 × 17 ordered pairs, minus the reversed Flying Squirrel that doesn't exist
        XCTAssertEqual(catalog.hybridCount, 305)
    }

    func testNamedHybridsMatchTheNamingRule() {
        XCTAssertEqual(catalog.hybrid(features: "owl", body: "cat")?.name, "Owlcat")
        XCTAssertEqual(catalog.hybrid(features: "cat", body: "owl")?.isPlaceholder, true)
        XCTAssertEqual(catalog.hybrid(features: "redpanda", body: "fox")?.name, "Ember Fox")
        XCTAssertEqual(catalog.hybrid(features: "squirrel", body: "bat")?.id, "flyingsquirrel", "only one version")
        XCTAssertEqual(catalog.hybrid(features: "bat", body: "squirrel")?.id, "flyingsquirrel")
    }

    func testRarityIsTheRarestParent() {
        XCTAssertEqual(catalog.hybrid(features: "fox", body: "cat")?.rarity, .common)
        XCTAssertEqual(catalog.hybrid(features: "owl", body: "cat")?.rarity, .uncommon)
        XCTAssertEqual(catalog.hybrid(features: "snowleopard", body: "fox")?.rarity, .superRare)
    }

    func testEveryRecipeIngredientIsANamedHybrid() {
        let named = Set(catalog.hybrids.map(\.id))
        for m in catalog.mythics { for ingredient in m.recipe { XCTAssertTrue(named.contains(ingredient), ingredient) } }
    }

    func testPairingRules() {
        guard case let .hybrid(aLeads, bLeads) = catalog.pairingOutcome("owl", "cat") else { return XCTFail() }
        XCTAssertEqual(aLeads.name, "Catowl", "owl leads -> owl body")
        XCTAssertEqual(bLeads.name, "Owlcat")
        XCTAssertEqual(catalog.pairingOutcome("emberfox", "owlcat"), .mythic(catalog.info("phoenix")!))
        if case .notAllowed = catalog.pairingOutcome("owlcat", "foxcat") {} else { XCTFail("hybrids can't pair") }
        if case .notAllowed = catalog.pairingOutcome("owlcat", "fox") {} else { XCTFail("hybrid + base") }
        if case .notAllowed = catalog.pairingOutcome("fox", "fox") {} else { XCTFail("same species") }
    }

    func testWalkedWithMoreParentLeads() {
        var state = GameState(createdAt: now)
        let owl = engine.devGive("owl", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        guard case let .success(egg) = engine.startPairing(owl.id, cat.id, catalog: catalog, state: &state, now: now)
        else { return XCTFail() }
        XCTAssertEqual(egg.stepsRequired, 8_000, "uncommon")
        // Walk 1,000 with the owl, then 2,000 with the cat: cat leads -> Owlcat (cat body).
        engine.setBuddy(owl.id, state: &state)
        _ = engine.addSteps(1_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.eggs[0].steps, 2_000, "parent steps count double")
        XCTAssertEqual(state.eggs[0].leadingResult, "catowl")
        engine.setBuddy(cat.id, state: &state)
        _ = engine.addSteps(2_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.eggs[0].leadingResult, "owlcat")
        _ = engine.addSteps(2_000, through: now, state: &state, rng: &rng)
        XCTAssertTrue(state.eggs.isEmpty)
        let baby = state.kin.last!
        XCTAssertEqual(baby.species, "owlcat")
        XCTAssertEqual(baby.parentSpecies, ["owl", "cat"])
        XCTAssertEqual(state.kin.count, 3, "parents are kept")
    }

    func testStepsWithoutAParentStillCountOnce() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        let crow = engine.devGive("crow", state: &state, now: now)
        _ = engine.startPairing(fox.id, cat.id, catalog: catalog, state: &state, now: now)
        engine.setBuddy(crow.id, state: &state)
        _ = engine.addSteps(1_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.eggs[0].steps, 1_000)
    }

    func testOnePairingPerAnimal() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        let crow = engine.devGive("crow", state: &state, now: now)
        _ = engine.startPairing(fox.id, cat.id, catalog: catalog, state: &state, now: now)
        XCTAssertEqual(engine.startPairing(fox.id, crow.id, catalog: catalog, state: &state, now: now).failureValue, .alreadyPairing)
    }

    func testMythicRecipeMakesAMythicEgg() {
        var state = GameState(createdAt: now)
        let a = engine.devGive("batowl", state: &state, now: now)
        let b = engine.devGive("crowcat", state: &state, now: now)
        guard case let .success(egg) = engine.startPairing(a.id, b.id, catalog: catalog, state: &state, now: now)
        else { return XCTFail() }
        XCTAssertEqual(egg.stepsRequired, 30_000)
        _ = engine.addSteps(30_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.kin.last?.species, "mothman")
    }

    func testCatalogLooksUpGeneratedHybrids() {
        XCTAssertEqual(catalog.info("catowl")?.kind, .hybrid(features: "cat", body: "owl"))
        XCTAssertEqual(catalog.info("nessie")?.rarity, .mythic)
    }
}

extension Result {
    var failureValue: Failure? { if case let .failure(e) = self { return e } else { return nil } }
}
