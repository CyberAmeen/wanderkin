import Foundation
import XCTest
@testable import WanderkinCore

/// The Dec 13 2026 "five new ideas": walk log, Wanderer Passport, Field Notes, Kin Families, Berry Rain, Buddy Diary.
final class FunFeaturesTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var engine = GameEngine(balance: .standard, calendar: calendar, catalog: PairingTests.catalog)
    var rng = SeededRandom(seed: 11)

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func started(_ day: Int = 10) -> GameState {
        var s = GameState(createdAt: date(day, 3))
        engine.pickStarter(pattern: 0, state: &s, now: date(day, 3))
        return s
    }

    // MARK: Walk log

    func testShortBatchesLandInTheirHours() {
        var log = WalkLog()
        log.add(600, from: date(10, 5, 30), to: date(10, 6, 30), calendar: calendar)
        let d = log.day("2026-12-10")
        XCTAssertEqual(d.steps, 600)
        XCTAssertEqual(d.hours[5], 300)
        XCTAssertEqual(d.hours[6], 300)
        XCTAssertEqual(d.peak, .earlyMorning)
    }

    func testLongBatchesSplitAcrossDaysButNotHours() {
        var log = WalkLog()
        // Closed the app from 6 PM to 6 AM: half the time is each day.
        log.add(1_200, from: date(10, 18), to: date(11, 6), calendar: calendar)
        XCTAssertEqual(log.day("2026-12-10").steps, 600)
        XCTAssertEqual(log.day("2026-12-11").steps, 600)
        XCTAssertEqual(log.day("2026-12-11").hours.reduce(0, +), 0, "no hour gets credit for a long gap")
        XCTAssertNil(log.day("2026-12-11").peak)
    }

    func testAddStepsFillsTheLogWithWalkedStepsOnly() {
        var s = started()
        _ = engine.addSteps(1_000, through: date(10, 3, 30), partySize: 3, state: &s, rng: &rng)
        XCTAssertEqual(s.walkLog?.day("2026-12-10").steps, 1_000, "party bonus never counts")
    }

    // MARK: Passport

    func testTenThousandDayStampAndClaim() {
        var s = started()
        _ = engine.addSteps(9_000, through: date(10, 4), state: &s, rng: &rng)
        XCTAssertFalse(engine.hasStamp("day10k", state: s))
        _ = engine.addSteps(1_000, through: date(10, 5), state: &s, rng: &rng)
        XCTAssertTrue(engine.hasStamp("day10k", state: s))
        XCTAssertTrue(s.passport?.unseen.contains("day10k") ?? false)
        let before = s.wallet ?? 0
        let reward = engine.unclaimedStampRewards(s)
        XCTAssertGreaterThan(reward, 0)
        XCTAssertEqual(engine.claimStampRewards(state: &s), reward)
        XCTAssertEqual(s.wallet, before + reward)
        XCTAssertEqual(engine.claimStampRewards(state: &s), 0, "pays once")
    }

    func testStampsDontTouchTheWelcomeTrailStampsOrWallet() {
        var s = started()
        let wallet0 = s.wallet ?? 0
        _ = engine.addSteps(12_000, through: date(10, 9), state: &s, rng: &rng)
        XCTAssertEqual(s.stamps, ["trailblazer"])
        XCTAssertTrue(engine.hasStamp("trailblazer", state: s))
        XCTAssertTrue(engine.hasStamp("day10k", state: s))
        // The wallet only got steps + Welcome Trail bonus, not stamp rewards (those wait to be claimed).
        XCTAssertEqual(s.wallet, wallet0 + 12_000 + 500)
    }

    func testEarlyBirdNeedsARealEarlyWalk() {
        var s = started()
        // Steps walked overnight and counted at 6 AM: not an early walk.
        _ = engine.addSteps(3_000, through: date(10, 6), state: &s, rng: &rng)
        XCTAssertFalse(engine.hasStamp("earlybird", state: s))
        _ = engine.addSteps(1_100, through: date(10, 6, 50), state: &s, rng: &rng)
        XCTAssertTrue(engine.hasStamp("earlybird", state: s))
    }

    func testTitlesOnlyFromEarnedStamps() {
        var s = started()
        engine.wearTitle("marathon", state: &s)
        XCTAssertNil(engine.wornTitle(s))
        _ = engine.addSteps(10_000, through: date(10, 4), state: &s, rng: &rng)
        engine.wearTitle("day10k", state: &s)
        XCTAssertEqual(engine.wornTitle(s), "Ten Thousand")
        engine.wearTitle(nil, state: &s)
        XCTAssertNil(engine.wornTitle(s))
    }

    func testCollectorStamps() {
        var s = started()
        engine.devGive("owlcat", state: &s, now: date(10, 4))
        engine.devGive("phoenix", morph: .shadow, state: &s, now: date(10, 4))
        engine.refreshPassport(state: &s)
        for id in ["hybrid", "mythic", "morph"] { XCTAssertTrue(engine.hasStamp(id, state: s), id) }
        XCTAssertFalse(engine.hasStamp("starlit", state: s))
    }

    func testEveryStampIdIsUnique() {
        XCTAssertEqual(Set(Passport.stamps.map(\.id)).count, Passport.stamps.count)
    }

    // MARK: Field Notes

    func testFieldNotesFillAndClaim() {
        var s = started()
        let fox = engine.devGive("fox", state: &s, now: date(10, 4))
        let cat = engine.devGive("cat", state: &s, now: date(10, 4))
        engine.setBuddy(fox.id, state: &s)
        var p = engine.fieldNotes("fox", rarity: .common, state: s)
        XCTAssertEqual(p.done, [.spotted])

        // Walk to Grown with the fox: strides and raised.
        _ = engine.addSteps(30_000, through: date(10, 5), state: &s, rng: &rng)
        p = engine.fieldNotes("fox", rarity: .common, state: s)
        XCTAssertEqual(p.done, [.spotted, .strides, .raised])
        XCTAssertTrue(s.fieldNotes?.raised.contains("fox") ?? false)
        XCTAssertNil(engine.claimFieldNotes("fox", rarity: .common, state: &s), "not complete yet")

        // A Journey with the fox (buddy goes to the cat first).
        engine.setBuddy(cat.id, state: &s)
        guard case .success(let trip) = engine.sendOnExpedition(fox.id, length: .long, state: &s, now: date(10, 6)) else {
            return XCTFail("trip")
        }
        _ = engine.addSteps(15_000, through: date(10, 7), state: &s, rng: &rng)
        _ = engine.collectExpedition(trip.id, decor: DecorCatalog(items: []), state: &s, rng: &rng)
        p = engine.fieldNotes("fox", rarity: .common, state: s)
        XCTAssertTrue(p.canClaim)
        let w = s.wallet ?? 0
        XCTAssertEqual(engine.claimFieldNotes("fox", rarity: .common, state: &s), FieldNotesBalance().reward(.common))
        XCTAssertEqual(s.wallet, w + FieldNotesBalance().reward(.common))
        XCTAssertNil(engine.claimFieldNotes("fox", rarity: .common, state: &s), "claims once")
        XCTAssertEqual(engine.studiedCount(s), 1)
    }

    func testShortTripsDontCountAsFarAfield() {
        var s = started()
        let fox = engine.devGive("fox", state: &s, now: date(10, 4))
        let cat = engine.devGive("cat", state: &s, now: date(10, 4))
        engine.setBuddy(fox.id, state: &s)
        guard case .success(let trip) = engine.sendOnExpedition(cat.id, length: .short, state: &s, now: date(10, 4)) else {
            return XCTFail("trip")
        }
        _ = engine.addSteps(2_000, through: date(10, 5), state: &s, rng: &rng)
        _ = engine.collectExpedition(trip.id, decor: DecorCatalog(items: []), state: &s, rng: &rng)
        XCTAssertFalse(engine.fieldNotes("cat", rarity: .common, state: s).done.contains(.farAfield))
    }

    // MARK: Kin Families

    func testFamiliesCoverEveryHybridOnce() {
        let sets = PairingTests.catalog.kinSets()
        let families = sets.filter { if case .family = $0.kind { return true } else { return false } }
        XCTAssertEqual(families.count, 18)
        let fox = families.first { $0.id == "family_fox" }!
        XCTAssertEqual(fox.members.count, 35, "fox + 17 partners x 2 versions")
        XCTAssertEqual(Set(fox.members).count, fox.members.count)
        let bat = families.first { $0.id == "family_bat" }!
        XCTAssertEqual(bat.members.count, 34, "Flying Squirrel has one version")
        XCTAssertTrue(sets.contains { $0.id == "set_legends" && $0.members.count == 8 })
    }

    func testFamilyTiersAndClaim() {
        var s = started()
        let fox = PairingTests.catalog.kinSets().first { $0.id == "family_fox" }!
        for id in fox.members.prefix(5) { s.markDiscovered(id) }
        var p = engine.setProgress(fox, state: s)
        XCTAssertEqual(p.reached, [.bronze])
        let w = s.wallet ?? 0
        XCTAssertEqual(engine.claimSet(fox, state: &s), FamiliesBalance().familyReward(.bronze))
        XCTAssertEqual(s.wallet, w + FamiliesBalance().familyReward(.bronze))
        XCTAssertEqual(engine.claimSet(fox, state: &s), 0)
        for id in fox.members { s.markDiscovered(id) }
        p = engine.setProgress(fox, state: s)
        XCTAssertEqual(p.unclaimed, [.silver, .gold])
        XCTAssertTrue(p.isComplete)
        XCTAssertEqual(engine.claimSet(fox, state: &s), 1_000 + 5_000)
        engine.refreshPassport(state: &s)
        XCTAssertTrue(engine.hasStamp("set1", state: s))
    }

    // MARK: Berry Rain

    func testRoundLengthGrowsWithTodaysSteps() {
        let r = BerryRainBalance()
        XCTAssertEqual(r.roundSeconds(stepsToday: 0), 20)
        XCTAssertEqual(r.roundSeconds(stepsToday: 5_000), 30)
        XCTAssertEqual(r.roundSeconds(stepsToday: 90_000), 60)
    }

    func testComboMultiplierAndPinecones() {
        var sc = BerryRainScore()
        for _ in 0..<9 { sc.catchDrop(.berry) }
        XCTAssertEqual(sc.points, 9)
        XCTAssertEqual(sc.catchDrop(.berry), 2, "10th in a row doubles")
        sc.catchDrop(.pinecone)
        XCTAssertEqual(sc.combo, 0)
        XCTAssertEqual(sc.catchDrop(.honey), 3)
        XCTAssertEqual(sc.bestCombo, 10)
    }

    func testTreatsOnlyForTheFirstRoundsEachDay() {
        var s = started()
        var sc = BerryRainScore()
        for _ in 0..<40 { sc.catchDrop(.berry) }
        sc.catchDrop(.starfruit)
        let wallet = s.wallet
        let first = engine.finishBerryRain(sc, state: &s, now: date(10, 12))
        XCTAssertTrue(first.rewarded)
        XCTAssertEqual(first.treats[.starfruit], 1)
        XCTAssertEqual(first.treats[.berries], BerryRainBalance().maxTreatsPerRound)
        XCTAssertTrue(first.newBest)
        XCTAssertEqual(s.wallet, wallet, "never pays wallet steps")
        let second = engine.finishBerryRain(sc, state: &s, now: date(10, 13))
        XCTAssertNil(second.treats[.starfruit], "one starfruit a day")
        XCTAssertFalse(second.newBest)
        _ = engine.finishBerryRain(sc, state: &s, now: date(10, 14))
        let fourth = engine.finishBerryRain(sc, state: &s, now: date(10, 15))
        XCTAssertFalse(fourth.rewarded)
        XCTAssertTrue(fourth.treats.isEmpty)
        XCTAssertEqual(engine.berryRoundsLeft(state: s, now: date(10, 16)), 0)
        XCTAssertEqual(engine.berryRoundsLeft(state: s, now: date(11, 9)), 3, "resets tomorrow")
        engine.refreshPassport(state: &s)
        XCTAssertTrue(engine.hasStamp("berry100", state: s))
    }

    func testDropsAreMostlyGood() {
        var r = SeededRandom(seed: 5)
        let drops = (0..<1_000).map { _ in BerryDrop.random(using: &r) }
        let pinecones = drops.filter { $0 == .pinecone }.count
        XCTAssertGreaterThan(pinecones, 60)
        XCTAssertLessThan(pinecones, 250)
        XCTAssertTrue(drops.contains(.starfruit))
    }

    // MARK: Buddy Diary

    func testDiaryRecordsTheDayAndWritesAPage() {
        var s = started()
        _ = engine.addSteps(1_000, through: date(10, 18), state: &s, rng: &rng)  // starter hatches
        let day = s.diary?.last
        XCTAssertEqual(day?.id, "2026-12-10")
        XCTAssertEqual(day?.hatched.count, 1)
        XCTAssertEqual(day?.discovered.count, 1)
        XCTAssertNotNil(day?.buddyID)
        let writer = DiaryWriter { $0.capitalized }
        let page = writer.page(for: day!, walk: s.walkLog!.day(day!.id), temperament: .grumpy)
        XCTAssertEqual(page.steps, 1_000)
        XCTAssertTrue(page.lines[0].contains("1,000") || page.lines[0].contains("1000"), page.lines[0])
        XCTAssertGreaterThanOrEqual(page.lines.count, 2)
        XCTAssertEqual(page, writer.page(for: day!, walk: s.walkLog!.day(day!.id), temperament: .grumpy), "same day reads the same")
    }

    func testDiaryKeepsThirtyDays() {
        var s = started(1)
        for d in 1...31 {
            let t = calendar.date(byAdding: .day, value: d, to: date(1, 12))!
            _ = engine.addSteps(100, through: t, state: &s, rng: &rng)
        }
        XCTAssertEqual(s.diary?.count, DiaryRules.keepDays)
    }

    func testEveryTemperamentHasAVoice() {
        for t in Temperament.allCases {
            let v = DiaryWriter.voices[t]
            XCTAssertNotNil(v, t.rawValue)
            XCTAssertEqual(v?.steps.count, 4, t.rawValue)
        }
    }
}
