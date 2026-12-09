import Foundation
import XCTest
@testable import WanderkinCore

final class CommunityTests: XCTestCase {
    let engine = GameEngine(calendar: Calendar(identifier: .gregorian))

    func testFirstKeysMatchTheServer() {
        XCTAssertEqual(WorldFirst.key(species: "fox", morph: nil), "fox_normal")
        XCTAssertEqual(WorldFirst.key(species: "owlcat", morph: .starlit), "owlcat_starlit")
        XCTAssertEqual(WorldFirst.parse("owlcat_starlit")?.species, "owlcat")
        XCTAssertEqual(WorldFirst.parse("owlcat_starlit")?.morph, .starlit)
        XCTAssertEqual(WorldFirst.parse("fox_normal")?.morph, nil)
        XCTAssertNil(WorldFirst.parse("fox_purple"))
    }

    func testMigrationMonthAndReward() throws {
        let dec31 = Date(timeIntervalSince1970: 1_798_761_540) // 2026-12-31 23:59 UTC
        XCTAssertEqual(Migration.month(of: dec31), "2026-12")
        let json = """
        {"version": 2, "events": [], "migrations": [{"month": "2026-12", "title": "Walk to the Moon",
         "blurb": "Together, 384,400 km.", "goalKm": 384400, "rewardDecor": "lantern"}]}
        """
        let live = try LiveConfig.load(from: Data(json.utf8))
        let m = try XCTUnwrap(live.migration(at: dec31))
        XCTAssertNil(live.migration(at: dec31.addingTimeInterval(120)), "January has no goal")

        var state = GameState(createdAt: dec31)
        let short = MigrationStatus(month: "2026-12", totalSteps: 600_000_000, mySteps: 20_000, fetchedAt: dec31)
        XCTAssertTrue(short.goalReached(m))
        XCTAssertFalse(short.earnedReward(m), "15 km is under the 20 km minimum")
        XCTAssertNil(engine.claimMigrationReward(m, status: short, state: &state))

        let enough = MigrationStatus(month: "2026-12", totalSteps: 600_000_000, mySteps: 30_000, fetchedAt: dec31)
        XCTAssertEqual(engine.claimMigrationReward(m, status: enough, state: &state)?.item, "lantern")
        XCTAssertNil(engine.claimMigrationReward(m, status: enough, state: &state), "only once")
        XCTAssertEqual(state.decor?.count, 1)
        XCTAssertEqual(enough.progress(m), 1)
    }
}
