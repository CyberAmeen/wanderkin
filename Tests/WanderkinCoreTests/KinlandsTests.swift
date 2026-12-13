import Foundation
import XCTest
@testable import WanderkinCore

/// The Dec 13 2026 "five grand ideas": Kinlands Journey, the Ancients, the Caravan, Postcards, Legend Rumours.
final class KinlandsTests: XCTestCase {
    let engine = GameEngine()
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A player with a buddy fox and a cat, who has set out on the journey.
    func setOut() -> (GameState, fox: UUID, cat: UUID) {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        engine.startJourney(state: &state, now: now)
        return (state, fox.id, cat.id)
    }

    /// Walk this many km (in syncs under the per-sync cap).
    func walk(km: Double, _ state: inout GameState, at time: Date? = nil) {
        var rng = SeededRandom(seed: 1)
        var steps = Int((km * 1_000 / Kinlands.metresPerStep).rounded(.up))
        while steps > 0 {
            let n = min(steps, 90_000)
            _ = engine.addSteps(n, through: time ?? now, state: &state, rng: &rng)
            steps -= n
        }
    }

    // MARK: The map

    func testTheMapIsFifteenHundredKilometres() {
        XCTAssertEqual(Kinlands.regions.count, 8)
        XCTAssertEqual(Kinlands.totalKm, 1_500)
        XCTAssertEqual(Kinlands.startKm(of: "lanternrow"), 120)
        XCTAssertEqual(Kinlands.region(atKm: 0).id, "hearthmeadow")
        XCTAssertEqual(Kinlands.region(atKm: 125).id, "lanternrow")
        XCTAssertEqual(Kinlands.region(atKm: 5_000).id, "dustbloom")
        XCTAssertEqual(Set(Kinlands.regions.map(\.ancient.id)).count, 8)
    }

    func testAncientsRememberEveryLaunchMythic() {
        let legends = Set(Kinlands.regions.map(\.ancient.legend))
        XCTAssertEqual(legends, ["phoenix", "kitsune", "griffin", "dragon", "thunderbird", "mothman", "ahuizotl", "nessie"])
        XCTAssertEqual(legends, Set(PairingTests.catalog.mythics.map(\.id)))
    }

    func testLandmarksAreSpacedAndStayOutOfTheAncientsStretch() {
        let all = Kinlands.landmarks
        XCTAssertGreaterThan(all.count, 150)
        XCTAssertEqual(all.map(\.id), Array(0..<all.count))
        for r in Kinlands.regions {
            let here = all.filter { $0.regionID == r.id }
            XCTAssertFalse(here.isEmpty, r.id)
            XCTAssertEqual(Set(here.map(\.name)).count, here.count, "names are unique within \(r.id)")
            let start = Kinlands.startKm(of: r.id)
            for l in here {
                XCTAssertGreaterThanOrEqual(l.atKm, start + 2.5)
                XCTAssertLessThanOrEqual(l.atKm, start + r.lengthKm - Kinlands.ancientWalkKm)
                XCTAssertTrue(l.name.hasPrefix("The "))
            }
            for (a, b) in zip(here, here.dropFirst()) {
                XCTAssertGreaterThanOrEqual(b.atKm - a.atKm, 4.9)
                XCTAssertLessThanOrEqual(b.atKm - a.atKm, 8.1)
            }
        }
    }

    func testComparisonsInHumanTerms() {
        XCTAssertNil(Kinlands.comparison(forKm: 5))
        XCTAssertEqual(Kinlands.comparison(forKm: 9), "the height of Mount Everest")
        XCTAssertEqual(Kinlands.comparison(forKm: 50), "a marathon")
    }

    // MARK: The journey

    func testNothingMovesUntilYouSetOut() {
        var state = GameState(createdAt: now)
        _ = engine.devGive("fox", state: &state, now: now)
        walk(km: 10, &state)
        XCTAssertNil(state.journey)
        XCTAssertTrue(engine.landmarksReached(state).isEmpty)
        XCTAssertEqual(engine.nextLandmark(state), Kinlands.landmarks.first)
    }

    func testWalkingPassesLandmarksAndPaysWhenCollected() {
        var (state, _, _) = setOut()
        XCTAssertEqual(engine.stepsToNextLandmark(state), Int((2_500 / Kinlands.metresPerStep).rounded(.up)))
        walk(km: 30, &state)
        XCTAssertEqual(state.journey?.km ?? 0, 30, accuracy: 0.01)
        let reached = engine.landmarksReached(state)
        XCTAssertGreaterThanOrEqual(reached.count, 3)
        let waiting = engine.journeyFindsWaiting(state)
        XCTAssertEqual(waiting, reached.count * KinlandsBalance().landmarkReward)
        let wallet = state.wallet ?? 0
        let finds = engine.collectJourneyFinds(state: &state)
        XCTAssertEqual(finds.landmarks, reached)
        XCTAssertEqual(state.wallet, wallet + waiting)
        XCTAssertEqual(finds.treats[.seeds] ?? 0, reached.filter { ($0.id + 1) % 3 == 0 }.count)
        XCTAssertEqual(state.supplies?.count(.seeds) ?? 0, finds.treats[.seeds] ?? 0)
        XCTAssertEqual(engine.journeyFindsWaiting(state), 0, "nothing is paid twice")
        XCTAssertTrue(engine.collectJourneyFinds(state: &state).landmarks.isEmpty)
    }

    func testPartyBonusDoesNotMoveYouOnTheMap() {
        var (state, _, _) = setOut()
        var rng = SeededRandom(seed: 2)
        _ = engine.addSteps(4_000, through: now, partySize: 4, state: &state, rng: &rng)
        XCTAssertEqual(state.journey?.metres ?? 0, 3_000, accuracy: 0.01)
    }

    func testTheJourneyStopsAtTheFarCoast() {
        var (state, _, _) = setOut()
        walk(km: 1_600, &state)
        XCTAssertEqual(state.journey?.km, Kinlands.totalKm)
        XCTAssertNil(engine.nextLandmark(state))
        XCTAssertNil(engine.stepsToNextLandmark(state))
        XCTAssertEqual(state.journey?.ancientsMet.count, 8)
        XCTAssertEqual(state.journey?.arrived.count, 7)
        XCTAssertEqual(state.journey?.rumours.count, 24, "every legend, all three parts")
        let met = engine.stampConditionsMet(state)
        XCTAssertTrue(met.isSuperset(of: ["ancient1", "ancients", "kinlands"]))
    }

    // MARK: The Ancients

    func testMeetingTheFirstAncientBlessesYouForAWeek() {
        var (state, _, _) = setOut()
        walk(km: 119, &state)
        XCTAssertTrue(state.journey?.ancientsMet.isEmpty ?? false)
        XCTAssertFalse(engine.isBlessed(state, now: now))
        walk(km: 1.5, &state)
        XCTAssertEqual(state.journey?.ancientsMet, ["oldshell"])
        XCTAssertEqual(state.journey?.arrived, ["lanternrow"])
        XCTAssertEqual(state.journey?.unseen, ["oldshell", "lanternrow"])
        XCTAssertTrue(state.journey?.rumours.contains("thunderbird.3") ?? false)
        XCTAssertTrue(engine.isBlessed(state, now: now.addingTimeInterval(6 * 86_400)))
        XCTAssertFalse(engine.isBlessed(state, now: now.addingTimeInterval(8 * 86_400)))
        XCTAssertEqual(engine.morphBoost(state, at: now), Kinlands.blessingBoost)
        // The arrival reward waits with the landmark finds.
        XCTAssertGreaterThanOrEqual(engine.journeyFindsWaiting(state), KinlandsBalance().arrivalReward)
    }

    func testBlessingAndSkyEventsTakeTheHigherBoost() {
        var (state, _, _) = setOut()
        let e = GameEngine(live: LiveConfig(flags: ["skyEvents": true]))
        state.journey?.blessingUntil = now.addingTimeInterval(86_400)
        let sky = e.live!.skyBoost(at: now)
        let boost = e.morphBoost(state, at: now)
        XCTAssertEqual(boost.shadow, max(sky.shadow, 1.5))
        XCTAssertEqual(boost.cloud, max(sky.cloud, 1.5))
        XCTAssertEqual(boost.starlit, max(sky.starlit, 1.5))
        XCTAssertEqual(e.morphBoost(state, at: now.addingTimeInterval(2 * 86_400)), sky)
    }

    // MARK: Legend rumours

    func testRumoursComeInThreesAndTheFirstTwoWaitAtLandmarks() {
        XCTAssertEqual(Legends.rumours.count, 24)
        for r in Kinlands.regions {
            let legend = r.ancient.legend
            guard let a = Legends.landmark(for: "\(legend).1"), let b = Legends.landmark(for: "\(legend).2") else {
                return XCTFail("no landmark for \(legend)")
            }
            XCTAssertLessThan(a, b)
            XCTAssertEqual(Kinlands.landmarks[a].regionID, r.id, "heard while crossing the Ancient's region")
            XCTAssertEqual(Kinlands.landmarks[b].regionID, r.id)
            XCTAssertNil(Legends.landmark(for: "\(legend).3"), "the last part is the Ancient's to tell")
        }
    }

    func testWalkingPastARumourLandmarkHearsIt() {
        var (state, _, _) = setOut()
        let first = Legends.landmark(for: "thunderbird.1")!
        walk(km: Kinlands.landmarks[first].atKm + 0.1, &state)
        XCTAssertEqual(state.journey?.rumours, ["thunderbird.1"])
        XCTAssertEqual(Legends.heard("thunderbird", in: state), 1)
    }

    // MARK: Caravan

    func testCaravanRulesAndTravels() {
        var (state, fox, cat) = setOut()
        XCTAssertEqual(engine.setInCaravan(fox, true, state: &state), .isBuddy)
        XCTAssertEqual(engine.setInCaravan(UUID(), true, state: &state), .notOwned)
        XCTAssertEqual(engine.setInCaravan(cat, true, state: &state), nil)
        for s in ["owl", "bat", "otter", "deer", "bear"] { _ = engine.devGive(s, state: &state, now: now) }
        let others = state.kin.map(\.id).filter { $0 != fox && $0 != cat }
        for id in others.prefix(4) { XCTAssertEqual(engine.setInCaravan(id, true, state: &state), nil) }
        XCTAssertEqual(engine.setInCaravan(others[4], true, state: &state), .full)

        walk(km: 125, &state)
        let catTravels = state.kin.first { $0.id == cat }?.travels
        XCTAssertEqual(catTravels?.km ?? 0, 125, accuracy: 0.01)
        XCTAssertEqual(catTravels?.regions, ["hearthmeadow", "lanternrow"])
        XCTAssertEqual(catTravels?.ancients, ["oldshell"])
        XCTAssertEqual(state.kin.first { $0.id == fox }?.travels?.ancients, ["oldshell"], "the buddy travels too")
        XCTAssertNil(state.kin.first { $0.id == others[4] }?.travels, "left at home")

        XCTAssertEqual(engine.setInCaravan(cat, false, state: &state), nil)
        XCTAssertFalse(state.journey?.caravan.contains(cat) ?? true)
    }

    func testCaravanNeedsTheJourney() {
        var state = GameState(createdAt: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        XCTAssertEqual(engine.setInCaravan(cat.id, true, state: &state), .notStarted)
    }

    // MARK: Postcards

    func testTripsToReachedLandmarksSendPostcards() throws {
        var (state, _, cat) = setOut()
        var rng = SeededRandom(seed: 5)
        let decor = DecorCatalog(items: [])
        XCTAssertEqual(engine.sendToLandmark(cat, length: .short, landmark: 0, state: &state, now: now),
                       .failure(.notOwned), "can't send a kin somewhere you haven't been")
        walk(km: 3, &state)
        guard case .success(let trip) = engine.sendToLandmark(cat, length: .short, landmark: 0, state: &state, now: now)
        else { return XCTFail() }
        XCTAssertEqual(trip.destination, 0)
        walk(km: 2, &state)
        _ = engine.collectExpedition(trip.id, decor: decor, state: &state, rng: &rng)
        let card = try XCTUnwrap(state.journey?.postcards.first)
        XCTAssertEqual(card.landmark, 0)
        XCTAssertEqual(card.species, "cat")
        let text = PostcardWriter.text(card) { $0.capitalized }
        XCTAssertTrue(text.contains("Cat"), text)
        XCTAssertEqual(text, PostcardWriter.text(card) { $0.capitalized }, "the same card always reads the same")
    }

    func testOldSavesLoadWithoutAJourney() throws {
        var state = GameState(createdAt: now)
        _ = engine.devGive("fox", state: &state, now: now)
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertNil(back.journey)
        XCTAssertNil(back.kin.first?.travels)
    }
}
