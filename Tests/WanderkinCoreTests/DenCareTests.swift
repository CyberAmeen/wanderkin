import Foundation
import XCTest
@testable import WanderkinCore

final class DenCareTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    /// 2027-01-15 at a given UTC hour.
    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: hour, minute: minute))!
    }

    func testBuyingTreatsAndToysSpendsSteps() {
        var state = GameState(createdAt: at(9))
        state.wallet = 1_000
        XCTAssertEqual(engine.buyTreat(.berries, count: 4, state: &state).success, 4)
        XCTAssertEqual(state.wallet, 800)
        XCTAssertEqual(engine.buyTreat(.starfruit, state: &state).failure, .notForSale)
        XCTAssertEqual(engine.buyToy(.ball, state: &state).success, .ball)
        XCTAssertEqual(state.wallet, 0)
        XCTAssertEqual(engine.buyToy(.ball, state: &state).failure, .alreadyOwned)
        XCTAssertEqual(engine.buyToy(.featherWand, state: &state).failure, .notEnoughSteps(missing: 1_800))
    }

    func testFeedingUsesATreatAndAddsBond() {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9))
        state.wallet = 500
        _ = engine.buyTreat(.fish, count: 1, state: &state)
        XCTAssertEqual(engine.feed(fox.id, .fish, state: &state, now: at(9), calendar: calendar).success, 3)
        XCTAssertEqual(state.supplies?.count(.fish), 0)
        XCTAssertEqual(engine.feed(fox.id, .fish, state: &state, now: at(9), calendar: calendar).failure, .noneLeft)
        XCTAssertEqual(state.denDay?.fed, [fox.id])
    }

    func testFeedingTheFavouriteDiscoversIt() {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9))
        let fav = fox.personality!.favoriteTreat
        var s = DenSupplies()
        s.treats[fav] = 2
        state.supplies = s
        _ = engine.feed(fox.id, fav, state: &state, now: at(9), calendar: calendar)
        XCTAssertTrue(state.kin[0].personality!.knows(.treat))
    }

    func testFriendshipGrowsWithADailyCap() {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9)), cat = engine.devGive("cat", state: &state, now: at(9))
        var total = 0
        for _ in 0..<20 { total += engine.addFriendship(fox.id, cat.id, state: &state, now: at(10), calendar: calendar) }
        XCTAssertEqual(total, Friendship.capPerPairPerDay)
        XCTAssertEqual(engine.friendship(cat.id, fox.id, state: state), Friendship.capPerPairPerDay, "order doesn't matter")
        XCTAssertEqual(engine.addFriendship(fox.id, fox.id, state: &state, now: at(10), calendar: calendar), 0)
        XCTAssertNil(engine.bestFriend(of: fox.id, state: state))
    }

    func testBestFriendIsTheClosestAboveTheBar() {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9))
        let cat = engine.devGive("cat", state: &state, now: at(9))
        let owl = engine.devGive("owl", state: &state, now: at(9))
        state.friendships = [KinPair(fox.id, cat.id): Friendship.bestFriendAt, KinPair(owl.id, fox.id): Friendship.bestFriendAt + 5]
        XCTAssertEqual(engine.bestFriend(of: fox.id, state: state), owl.id)
        XCTAssertEqual(engine.bestFriend(of: cat.id, state: state), fox.id)
        state.kin.removeAll { $0.id == owl.id } // traded away
        XCTAssertEqual(engine.bestFriend(of: fox.id, state: state), cat.id)
    }

    func testFriendshipsSurviveASaveRoundTrip() throws {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9)), cat = engine.devGive("cat", state: &state, now: at(9))
        engine.addFriendship(fox.id, cat.id, points: 3, state: &state, now: at(10), calendar: calendar)
        var s = DenSupplies()
        s.treats[.honey] = 2
        s.toys = [.ball]
        state.supplies = s
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
    }

    func testDenPhasesAndMeals() {
        XCTAssertEqual(DenPhase.at(at(6), calendar: calendar), .dawn)
        XCTAssertEqual(DenPhase.at(at(8), calendar: calendar), .morning)
        XCTAssertEqual(DenPhase.at(at(12), calendar: calendar), .midday)
        XCTAssertEqual(DenPhase.at(at(15), calendar: calendar), .afternoon)
        XCTAssertEqual(DenPhase.at(at(19), calendar: calendar), .sunset)
        XCTAssertEqual(DenPhase.at(at(23), calendar: calendar), .night)
        XCTAssertEqual(DenMeal.at(at(7, 30), calendar: calendar), .breakfast)
        XCTAssertEqual(DenMeal.at(at(12, 45), calendar: calendar), .lunch)
        XCTAssertEqual(DenMeal.at(at(18), calendar: calendar), .dinner)
        XCTAssertNil(DenMeal.at(at(15), calendar: calendar))
    }

    func testMoodFollowsTheDayAndCare() {
        var state = GameState(createdAt: at(9))
        let fox = engine.devGive("fox", state: &state, now: at(9))
        state.kin[0].personality?.temperament = .bold
        XCTAssertEqual(engine.mood(fox.id, state: state, now: at(23), calendar: calendar), .sleepy)
        XCTAssertEqual(engine.mood(fox.id, state: state, now: at(7, 30), calendar: calendar), .peckish, "breakfast time")
        var s = DenSupplies()
        s.treats[.berries] = 1
        state.supplies = s
        _ = engine.feed(fox.id, .berries, state: &state, now: at(7, 30), calendar: calendar)
        state.denDay?.wishes = []
        XCTAssertEqual(engine.mood(fox.id, state: state, now: at(7, 45), calendar: calendar), .happy)
        state.denDay?.wishes = [Wish(kinID: fox.id, kind: .photo)]
        XCTAssertEqual(engine.mood(fox.id, state: state, now: at(7, 45), calendar: calendar), .wishing)
    }

    func testLongTripsBringBackTreats() {
        var rng = SeededRandom(seed: 2)
        var starfruit = 0
        for _ in 0..<400 {
            let found = engine.tripTreats(.long, rng: &rng)
            XCTAssertGreaterThanOrEqual(found.count, 3)
            starfruit += found.filter { $0 == .starfruit }.count
        }
        XCTAssertGreaterThan(starfruit, 60)
        XCTAssertLessThan(starfruit, 140)
        XCTAssertEqual(engine.tripTreats(.short, rng: &rng).count, 1)
    }
}

extension Result {
    var success: Success? { if case let .success(v) = self { return v } else { return nil } }
}
