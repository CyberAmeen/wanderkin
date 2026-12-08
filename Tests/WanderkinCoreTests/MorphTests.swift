import Foundation
import XCTest
@testable import WanderkinCore

final class MorphTests: XCTestCase {
    let odds = MorphOdds()

    /// Run a rule many times and count outcomes.
    func tally(_ n: Int = 20_000, seed: UInt64 = 1, _ f: (inout SeededRandom) -> MorphResult) -> [String: Int] {
        var rng = SeededRandom(seed: seed)
        var counts: [String: Int] = [:]
        for _ in 0..<n {
            let r = f(&rng)
            let key = r.morph?.rawValue ?? r.carried.map { "carry-\($0.rawValue)" } ?? "normal"
            counts[key, default: 0] += 1
        }
        return counts
    }

    func testBaseOddsAreTiny() {
        let c = tally { MorphRules.roll(stepsWithSpecies: 0, odds: odds, rng: &$0) }
        let shadow = Double(c["shadow"] ?? 0) / 20_000
        XCTAssertEqual(shadow, 0.004, accuracy: 0.002)
        XCTAssertNil(c["starlit"])
    }

    func testWalkingRaisesOdds() {
        let c = tally { MorphRules.roll(stepsWithSpecies: 1_000_000, odds: odds, rng: &$0) }
        let shadow = Double(c["shadow"] ?? 0) / 20_000
        XCTAssertEqual(shadow, 0.024, accuracy: 0.005, "capped at base + 2%")
    }

    func testOneMorphParentMakesACarrier() {
        let c = tally { MorphRules.inherit(MorphTrait(morph: .shadow), MorphTrait(), stepsWithSpecies: 0, odds: odds, rng: &$0) }
        XCTAssertEqual(c, ["carry-shadow": 20_000])
    }

    func testMatchingParentsGiveFullMorph() {
        let a = tally { MorphRules.inherit(MorphTrait(morph: .cloud), MorphTrait(carried: .cloud), stepsWithSpecies: 0, odds: odds, rng: &$0) }
        XCTAssertEqual(a, ["cloud": 20_000])
        let b = tally { MorphRules.inherit(MorphTrait(carried: .shadow), MorphTrait(carried: .shadow), stepsWithSpecies: 0, odds: odds, rng: &$0) }
        XCTAssertEqual(b, ["shadow": 20_000])
    }

    func testCarrierBoostsOdds() {
        let c = tally { MorphRules.inherit(MorphTrait(carried: .cloud), MorphTrait(), stepsWithSpecies: 0, odds: odds, rng: &$0) }
        XCTAssertEqual(Double(c["cloud"] ?? 0) / 20_000, 0.15, accuracy: 0.02)
        XCTAssertEqual((c["cloud"] ?? 0) + (c["carry-cloud"] ?? 0), 20_000)
    }

    func testShadowPlusCloudCanMakeStarlit() {
        let c = tally { MorphRules.inherit(MorphTrait(morph: .shadow), MorphTrait(carried: .cloud), stepsWithSpecies: 0, odds: odds, rng: &$0) }
        XCTAssertEqual(Double(c["starlit"] ?? 0) / 20_000, 0.25, accuracy: 0.02)
    }

    func testStarlitIsUniqueAndStable() {
        var rng = SeededRandom(seed: 9)
        var seeds = Set<UInt64>()
        var named = 0
        for _ in 0..<2_000 {
            let r = MorphRules.inherit(MorphTrait(morph: .shadow), MorphTrait(morph: .cloud), stepsWithSpecies: 0, odds: odds, rng: &rng)
            if r.morph == .starlit {
                XCTAssertNotNil(r.starSeed)
                seeds.insert(r.starSeed!)
                if r.constellation != nil { named += 1 }
            }
        }
        XCTAssertGreaterThan(seeds.count, 400)
        XCTAssertGreaterThan(named, 10)
        XCTAssertEqual(StarPattern.stars(seed: 5, constellation: nil), StarPattern.stars(seed: 5, constellation: nil))
        XCTAssertNotEqual(StarPattern.stars(seed: 5, constellation: nil), StarPattern.stars(seed: 6, constellation: nil))
        XCTAssertEqual(StarPattern.stars(seed: 5, constellation: "Orion").filter(\.bright).count, 7)
    }

    func testPairingHatchInheritsMorph() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Data/species.json")
        let catalog = try SpeciesCatalog.load(from: url)
        let engine = GameEngine()
        let now = Date()
        var rng = SeededRandom(seed: 3)
        var state = GameState(createdAt: now)
        let owl = engine.devGive("owl", morph: .shadow, state: &state, now: now)
        let cat = engine.devGive("cat", morph: .shadow, state: &state, now: now)
        _ = engine.startPairing(owl.id, cat.id, catalog: catalog, state: &state, now: now)
        _ = engine.addSteps(10_000, through: now, state: &state, rng: &rng)
        XCTAssertEqual(state.kin.last?.morph, .shadow)
        XCTAssertEqual(state.kin.last?.title(speciesName: "Owlcat"), "Shadow Owlcat")
    }

    func testOldSavesStillLoad() throws {
        let old = #"{"version":1,"createdAt":0,"eggs":[],"kin":[{"id":"7F1F1E2A-6C1B-4D3E-9F00-000000000001","species":"fox","hatchedAt":0,"isFirstKin":true,"stepsTogether":5,"fromEgg":{"gift":{}}}],"totalSteps":5,"hasPickedStarter":true,"giftEggGranted":true}"#
        let state = try JSONDecoder().decode(GameState.self, from: Data(old.utf8))
        XCTAssertNil(state.kin[0].morph)
        XCTAssertNil(state.stepsWithSpecies)
    }
}
