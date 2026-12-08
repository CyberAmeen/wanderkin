import Foundation
import XCTest
@testable import WanderkinCore

final class TradeTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testAnyChangeResetsBothConfirmations() {
        var s = TradeSession(partnerName: "Pip")
        let fox = Wanderkin(species: "fox", hatchedAt: now, isFirstKin: false, fromEgg: .gift)
        let cat = Wanderkin(species: "cat", hatchedAt: now, isFirstKin: false, fromEgg: .gift)
        s.setOffer([fox], side: .me)
        s.setOffer([cat], side: .them)
        let r = s.revision
        XCTAssertTrue(s.confirm(.me, revision: r))
        XCTAssertTrue(s.confirm(.them, revision: r))
        XCTAssertTrue(s.isComplete)
        // A completed trade can't be changed.
        s.setOffer([], side: .them)
        XCTAssertTrue(s.isComplete)

        var t = TradeSession(partnerName: "Pip")
        t.setOffer([fox], side: .me)
        t.setOffer([cat], side: .them)
        let r1 = t.revision
        t.confirm(.me, revision: r1)
        // They swap their animal after I confirmed: my confirmation no longer counts.
        let owl = Wanderkin(species: "owl", hatchedAt: now, isFirstKin: false, fromEgg: .gift)
        t.setOffer([owl], side: .them)
        XCTAssertFalse(t.hasConfirmed(.me))
        // A confirmation for the old version is refused.
        XCTAssertFalse(t.confirm(.them, revision: r1))
        XCTAssertFalse(t.isComplete)
    }

    func testCompleteTradeMovesAnimalsAndHistory() {
        var state = GameState(createdAt: now)
        let first = engine.devGive("fox", state: &state, now: now) // buddy + First Kin
        let cat = engine.devGive("cat", state: &state, now: now)
        var theirs = Wanderkin(species: "owl", hatchedAt: now, isFirstKin: true, fromEgg: .gift)
        theirs.history = [KinHistoryEntry(kind: .traded, date: now, wanderer: "Pip")]

        var s = TradeSession(partnerName: "Sam")
        s.setOffer([first], side: .me)
        s.setOffer([theirs], side: .them)
        s.confirm(.me, revision: s.revision); s.confirm(.them, revision: s.revision)
        XCTAssertEqual(engine.completeTrade(s, me: "Amin", state: &state, now: now).failure, .isBuddy)

        var ok = TradeSession(partnerName: "Sam")
        ok.setOffer([cat], side: .me)
        ok.setOffer([theirs], side: .them)
        ok.confirm(.me, revision: ok.revision); ok.confirm(.them, revision: ok.revision)
        guard case .success(let arrived) = engine.completeTrade(ok, me: "Amin", state: &state, now: now) else { return XCTFail() }
        XCTAssertFalse(state.kin.contains { $0.id == cat.id })
        XCTAssertEqual(arrived.first?.history?.count, 2, "history travels and grows")
        XCTAssertEqual(arrived.first?.isFirstKin, false, "First Kin is only ever your own first")
        XCTAssertEqual(state.trades, 1)
        // The same trade can't be replayed: the cat is gone.
        XCTAssertEqual(engine.completeTrade(ok, me: "Amin", state: &state, now: now).failure, .notOwned)
    }

    func testUnconfirmedTradeDoesNothing() {
        var state = GameState(createdAt: now)
        _ = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        var s = TradeSession(partnerName: "Sam")
        s.setOffer([cat], side: .me)
        s.confirm(.me, revision: s.revision)
        XCTAssertEqual(engine.completeTrade(s, me: "A", state: &state, now: now).failure, .notConfirmed)
        XCTAssertEqual(state.kin.count, 2)
    }
}

final class CollectionTests: XCTestCase {
    func testBookCoversEverySpeciesOnce() {
        let c = PairingTests.catalog
        let all = c.book().flatMap(\.species).map(\.id)
        XCTAssertEqual(all.count, c.totalSpecies)
        XCTAssertEqual(Set(all).count, all.count)
    }

    // Amin (Dec 8): hybrid sections read "<Animal>-moded", e.g. "Raccoon-moded".
    func testHybridSectionsAreModed() {
        let titles = PairingTests.catalog.book().map(\.title)
        XCTAssertTrue(titles.contains { $0.hasSuffix("-moded") })
        XCTAssertFalse(titles.contains { $0.contains("-shaped") })
    }

    func testDiscoveryStaysAfterTrading() {
        let engine = GameEngine()
        let now = Date()
        var state = GameState(createdAt: now)
        _ = engine.devGive("fox", state: &state, now: now)
        let cat = engine.devGive("cat", state: &state, now: now)
        var s = TradeSession(partnerName: "Sam")
        s.setOffer([cat], side: .me)
        s.setOffer([Wanderkin(species: "owl", hatchedAt: now, isFirstKin: false, fromEgg: .gift)], side: .them)
        s.confirm(.me, revision: s.revision); s.confirm(.them, revision: s.revision)
        _ = engine.completeTrade(s, me: "A", state: &state, now: now)
        XCTAssertEqual(state.discoveredSpecies, ["fox", "cat", "owl"])
    }
}
