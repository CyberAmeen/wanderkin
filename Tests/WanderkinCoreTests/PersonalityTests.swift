import Foundation
import XCTest
@testable import WanderkinCore

final class PersonalityTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let calendar = Calendar(identifier: .gregorian)

    func testNewAnimalsGetAPersonality() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        XCTAssertNotNil(fox.personality)
        XCTAssertEqual(fox.hearts, 0)
    }

    func testPersonalityIsStableForAnAnimal() {
        var state = GameState(createdAt: now)
        var fox = engine.devGive("fox", state: &state, now: now)
        let first = fox.personality
        fox.personality = nil
        XCTAssertEqual(engine.rollPersonality(for: fox, state: state), first, "same id, same personality on every phone")
    }

    func testRepairGivesOldAnimalsAPersonality() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        state.buddyID = fox.id
        state.kin[0].personality = nil
        let notes = engine.repair(&state)
        XCTAssertEqual(notes, ["gave 1 animals their personality"])
        XCTAssertNotNil(state.kin[0].personality)
        XCTAssertEqual(engine.repair(&state), [])
    }

    func testOldSavesStillDecode() throws {
        var state = GameState(createdAt: now)
        _ = engine.devGive("cat", state: &state, now: now)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as! [String: Any]
        var kin = json["kin"] as! [[String: Any]]
        for key in ["personality", "bondPoints", "bondStepBase", "restSpot"] { kin[0][key] = nil }
        json["kin"] = kin
        json["denDay"] = nil
        let decoded = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.kin[0].personality)
    }

    func testSpeciesLeaningsShowUpMoreOften() {
        var rng = SeededRandom(seed: 7)
        var grumpyOrSleepy = 0
        for _ in 0..<2_000 {
            let t = Personality.roll(lean: ["cat"], rng: &rng).temperament
            if t == .grumpy || t == .sleepy { grumpyOrSleepy += 1 }
        }
        // Leaning ones weigh 3 of 14 each: about 43%, versus 20% unweighted.
        XCTAssertGreaterThan(grumpyOrSleepy, 700)
        XCTAssertLessThan(grumpyOrSleepy, 1_050)
    }

    func testHybridsUsuallyTakeAParentsTemperament() {
        var rng = SeededRandom(seed: 3)
        let a = Personality.roll(lean: [], rng: &rng), b = Personality.roll(lean: [], rng: &rng)
        var mom = a, dad = b
        mom.temperament = .playful
        dad.temperament = .dreamy
        var fromParents = 0
        for _ in 0..<2_000 {
            let t = Personality.roll(lean: ["otter", "owl"], parents: [mom, dad], rng: &rng).temperament
            if t == .playful || t == .dreamy { fromParents += 1 }
        }
        XCTAssertGreaterThan(fromParents, 1_550, "80% inherited plus some fresh rolls that match")
    }

    func testBondComesFromWalkingAndTouch() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        state.kin[0].stepsTogether = 10_000
        XCTAssertEqual(state.kin[0].bond, 20)
        XCTAssertEqual(state.kin[0].hearts, 1)
        XCTAssertEqual(engine.touch(fox.id, .sweetSpot, state: &state, now: now, calendar: calendar), 3)
        XCTAssertEqual(state.kin[0].bond, 23)
        XCTAssertEqual(Bond.toNextHeart(points: 23), 37)
        XCTAssertNil(Bond.toNextHeart(points: 5_000))
        XCTAssertEqual(Bond.hearts(points: 99_999), 10)
    }

    func testTouchBondIsCappedEachDay() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        var total = 0
        for _ in 0..<30 { total += engine.touch(fox.id, .treat(.honey), state: &state, now: now, calendar: calendar) }
        XCTAssertEqual(total, Bond.touchCapPerDay)
        let tomorrow = now.addingTimeInterval(86_400)
        XCTAssertEqual(engine.touch(fox.id, .pet, state: &state, now: tomorrow, calendar: calendar), 1)
    }

    func testTouchDiscoversLikes() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        let p = fox.personality!
        engine.touch(fox.id, .pet, state: &state, now: now, calendar: calendar)
        XCTAssertFalse(state.kin[0].personality!.knows(.sweetSpot))
        engine.touch(fox.id, .sweetSpot, state: &state, now: now, calendar: calendar)
        engine.touch(fox.id, .treat(p.favoriteTreat), state: &state, now: now, calendar: calendar)
        engine.discoverFavoriteDecor(fox.id, state: &state)
        let known = state.kin[0].personality!
        XCTAssertTrue(known.knows(.sweetSpot) && known.knows(.treat) && known.knows(.decor))
        XCTAssertFalse(known.knows(.toy))
        engine.touch(fox.id, .sweetSpot, state: &state, now: now, calendar: calendar)
        XCTAssertEqual(state.kin[0].personality!.discovered?.count, 3, "no duplicates")
    }

    func testWishesRefreshDailyAndPayOnce() {
        var state = GameState(createdAt: now)
        for s in ["fox", "cat", "owl", "otter"] { _ = engine.devGive(s, state: &state, now: now) }
        var rng = SeededRandom(seed: 11)
        let today = engine.denDay(state: &state, now: now, calendar: calendar, rng: &rng)
        XCTAssertTrue((1...GameEngine.maxWishesPerDay).contains(today.wishes.count))
        XCTAssertEqual(Set(today.wishes.map(\.kinID)).count, today.wishes.count, "one wish per animal")
        XCTAssertEqual(engine.denDay(state: &state, now: now.addingTimeInterval(60), calendar: calendar, rng: &rng), today)

        guard let wish = today.wishes.first(where: { if case .walk = $0.kind { false } else { true } }) else { return }
        state.wallet = 0
        let before = state.kin.first { $0.id == wish.kinID }!.bond
        XCTAssertEqual(engine.grantWish(wish.id, state: &state), wish.kind.reward)
        XCTAssertEqual(state.wallet, wish.kind.reward)
        XCTAssertEqual(state.kin.first { $0.id == wish.kinID }!.bond, before + Bond.wishPoints)
        XCTAssertNil(engine.grantWish(wish.id, state: &state), "a wish pays once")

        let tomorrow = engine.denDay(state: &state, now: now.addingTimeInterval(86_400), calendar: calendar, rng: &rng)
        XCTAssertNotEqual(tomorrow.day, today.day)
        XCTAssertTrue(tomorrow.wishes.allSatisfy { !$0.granted })
    }

    func testWishesOnlyAskForWhatTheDenCanDo() {
        var state = GameState(createdAt: now)
        for s in ["fox", "cat", "owl"] { _ = engine.devGive(s, state: &state, now: now) }
        var rng = SeededRandom(seed: 5)
        for d in 0..<30 {
            let day = engine.denDay(state: &state, now: now.addingTimeInterval(Double(d) * 86_400), calendar: calendar,
                                    allowed: { if case .walk = $0 { true } else { false } }, rng: &rng)
            XCTAssertTrue(day.wishes.allSatisfy { if case .walk = $0.kind { true } else { false } })
        }
        let none = engine.denDay(state: &state, now: now.addingTimeInterval(40 * 86_400), calendar: calendar,
                                 allowed: { _ in false }, rng: &rng)
        XCTAssertTrue(none.wishes.isEmpty)
    }

    func testWalkWishNeedsTheSteps() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        var day = DenDay(day: DayKey.of(now, calendar: calendar))
        let wish = Wish(kinID: fox.id, kind: .walk(steps: 3_000))
        day.wishes = [wish]
        day.buddyStepsAtStart = [fox.id: 0]
        state.denDay = day
        state.kin[0].stepsTogether = 2_000
        XCTAssertNil(engine.grantWish(wish.id, state: &state))
        state.kin[0].stepsTogether = 3_100
        XCTAssertEqual(engine.grantWish(wish.id, state: &state), 150)
    }

    func testWishesMatchWhatThePlayerDid() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        var day = DenDay(day: DayKey.of(now, calendar: calendar))
        day.wishes = [Wish(kinID: fox.id, kind: .pet(.chin)), Wish(kinID: fox.id, kind: .treat(.fish))]
        state.denDay = day
        XCTAssertEqual(engine.wishesMatching(fox.id, .pet(.back), state: state).count, 1)
        XCTAssertEqual(engine.wishesMatching(fox.id, .treat(.honey), state: state).count, 0)
        XCTAssertEqual(engine.wishesMatching(fox.id, .treat(.fish), state: state).count, 1)
    }

    func testRestSpotStaysInTheDen() {
        var state = GameState(createdAt: now)
        let fox = engine.devGive("fox", state: &state, now: now)
        engine.setRestSpot(fox.id, x: 1.4, depth: -0.2, state: &state)
        XCTAssertEqual(state.kin[0].restSpot, DenSpot(x: 1, depth: 0))
    }

    func testTemperamentShapesBehaviour() {
        XCTAssertGreaterThan(DenBehaviour.weights(.sleepy).nap, DenBehaviour.weights(nil).nap)
        XCTAssertGreaterThan(DenBehaviour.weights(.shy).hide, 0)
        XCTAssertEqual(DenBehaviour.weights(nil).hide, 0)
    }

    func testElderKeepsTheStrongestBond() {
        var state = GameState(createdAt: now)
        let foxes = (0..<4).map { _ in engine.devGive("fox", state: &state, now: now) }
        for i in state.kin.indices { state.kin[i].stepsTogether = engine.balance.grownAtSteps }
        state.kin[2].bondPoints = 400
        let closest = state.kin[2]
        guard case .success(let elder) = engine.mergeIntoElder(keeper: foxes[0].id, others: Array(foxes.dropFirst().map(\.id)),
                                                                state: &state) else { return XCTFail() }
        XCTAssertEqual(elder.bond, closest.bond)
        XCTAssertEqual(elder.personality, closest.personality)
    }

    func testBothRigsHaveTheDenClips() throws {
        let rigs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Wanderkin/Resources/Rigs")
        for name in ["small_quad", "bird"] {
            let rig = try JSONDecoder().decode(RigDefinition.self, from: Data(contentsOf: rigs.appendingPathComponent("\(name).json")))
            for clip in AnimationName.den { XCTAssertNotNil(rig.clip(clip), "\(name) \(clip.rawValue)") }
            XCTAssertEqual(rig.clip(.held)?.loop, true)
            XCTAssertEqual(rig.clip(.wriggle)?.loop, false)
        }
    }
}
