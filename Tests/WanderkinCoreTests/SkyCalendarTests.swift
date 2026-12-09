import Foundation
import XCTest
@testable import WanderkinCore

final class SkyCalendarTests: XCTestCase {
    func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        SkyCalendar.utc.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testMoonAgeMatchesKnownPhases() {
        XCTAssertEqual(SkyCalendar.moonAge(at: utc(2026, 12, 24, 1, 28)), 14.6, accuracy: 0.1)   // full moon
        XCTAssertEqual(SkyCalendar.moonAge(at: utc(2026, 12, 9, 12)), 0.05, accuracy: 0.1)       // new moon
        XCTAssertEqual(SkyCalendar.moonAge(at: SkyCalendar.referenceNewMoon), 0, accuracy: 1e-9)
        XCTAssertEqual(SkyCalendar.moonIllumination(at: utc(2026, 12, 24, 1, 28)), 1, accuracy: 0.02)
    }

    func testMoonWindowEdges() {
        let ref = SkyCalendar.referenceNewMoon
        func at(_ age: Double) -> Date { ref.addingTimeInterval(age * 86_400 + 100 * SkyCalendar.synodicMonth * 86_400) }
        XCTAssertTrue(SkyCalendar.activeKinds(at: at(13.81)).contains(.fullMoon))
        XCTAssertTrue(SkyCalendar.activeKinds(at: at(15.79)).contains(.fullMoon))
        XCTAssertFalse(SkyCalendar.activeKinds(at: at(13.7)).contains(.fullMoon))
        XCTAssertFalse(SkyCalendar.activeKinds(at: at(15.9)).contains(.fullMoon))
        XCTAssertTrue(SkyCalendar.activeKinds(at: at(28.51)).contains(.newMoon))
        XCTAssertTrue(SkyCalendar.activeKinds(at: at(0.99)).contains(.newMoon))
        XCTAssertFalse(SkyCalendar.activeKinds(at: at(1.1)).contains(.newMoon))
        XCTAssertFalse(SkyCalendar.activeKinds(at: at(28.4)).contains(.newMoon))
    }

    func testMeteorWindowIsPeakPlusMinusOneDay() {
        XCTAssertTrue(SkyCalendar.inMeteorWindow(utc(2027, 8, 11, 0, 30)))
        XCTAssertTrue(SkyCalendar.inMeteorWindow(utc(2027, 8, 13, 23, 30)))
        XCTAssertFalse(SkyCalendar.inMeteorWindow(utc(2027, 8, 10, 23)))
        XCTAssertFalse(SkyCalendar.inMeteorWindow(utc(2027, 8, 14, 1)))
        // Quadrantids straddle the new year.
        XCTAssertTrue(SkyCalendar.inMeteorWindow(utc(2027, 1, 2, 5)))
        XCTAssertFalse(SkyCalendar.inMeteorWindow(utc(2026, 12, 31, 12)))
    }

    func testStackingTakesHighestNotProduct() {
        // Eclipse day 2027-08-02 with an eclipse and (fake) meteor peak on the same day.
        let eclipse = utc(2027, 8, 12)
        let b = SkyCalendar.boost(at: utc(2027, 8, 12, 6), eclipses: [eclipse])
        XCTAssertEqual(b.starlit, 5)
        let meteorsOnly = SkyCalendar.boost(at: utc(2027, 8, 12, 6), eclipses: [])
        XCTAssertEqual(meteorsOnly.starlit, 3)
        // Dec 9 2026: new moon -> Shadow x2, nothing else.
        XCTAssertEqual(SkyCalendar.boost(at: utc(2026, 12, 9, 12)), SkyBoost(shadow: 2))
        // Dec 13 2026: Geminids.
        XCTAssertEqual(SkyCalendar.boost(at: utc(2026, 12, 13, 12)).starlit, 3)
    }

    func testUpcomingListsNextThree() {
        let next = SkyCalendar.upcoming(after: utc(2026, 12, 9, 12), count: 3)
        XCTAssertEqual(next.map(\.kind), [.meteorShower, .fullMoon, .meteorShower])
        XCTAssertEqual(SkyCalendar.utc.component(.day, from: next[0].starts), 12)
        XCTAssertEqual(SkyCalendar.utc.component(.month, from: next[2].starts), 1)
    }

    func testFlagOffMeansNoBoost() {
        let newMoon = utc(2026, 12, 9, 12)
        XCTAssertEqual(LiveConfig().skyBoost(at: newMoon), .none)
        XCTAssertEqual(LiveConfig(flags: ["skyEvents": true]).skyBoost(at: newMoon).shadow, 2)
    }

    func testBoostRaisesMorphRate() {
        var odds = MorphOdds()
        odds.baseChance = 0.1
        func count(_ sky: SkyBoost) -> Int {
            var rng = SeededRandom(seed: 7)
            return (0..<4000).filter { _ in
                MorphRules.roll(stepsWithSpecies: 0, odds: odds, sky: sky, rng: &rng).morph == .shadow
            }.count
        }
        let plain = count(.none), boosted = count(SkyBoost(shadow: 2))
        XCTAssertGreaterThan(boosted, plain * 17 / 10)
    }
}
