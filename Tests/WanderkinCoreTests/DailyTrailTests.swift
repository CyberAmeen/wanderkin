import Foundation
import XCTest
@testable import WanderkinCore

final class DailyTrailTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var engine = GameEngine(balance: .standard, calendar: calendar)

    func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func claim(_ state: inout GameState, day: Int, steps: Int = 5_000) -> Int? {
        engine.claimDailyTrail(stepsToday: steps, state: &state, now: date(day), calendar: calendar)
    }

    func testNeedsTheGoalFirst() {
        var s = GameState(createdAt: date(1))
        XCTAssertEqual(engine.dailyTrailStatus(stepsToday: 500, state: s, now: date(1), calendar: calendar),
                       .walking(stepsLeft: 1_500, reward: 100, streakAtRisk: false))
        XCTAssertNil(claim(&s, day: 1, steps: 1_999))
        XCTAssertEqual(s.wallet ?? 0, 0)
        XCTAssertEqual(claim(&s, day: 1, steps: 2_000), 100)
        XCTAssertEqual(s.wallet, 100)
    }

    func testOncePerDay() {
        var s = GameState(createdAt: date(1))
        XCTAssertEqual(claim(&s, day: 1), 100)
        XCTAssertNil(engine.claimDailyTrail(stepsToday: 9_000, state: &s, now: date(1, 23), calendar: calendar))
        XCTAssertEqual(engine.dailyTrailStatus(stepsToday: 9_000, state: s, now: date(1, 23), calendar: calendar),
                       .claimed(tomorrow: 150))
    }

    func testSevenDayCycleThenRepeats() {
        var s = GameState(createdAt: date(1))
        let paid = (1...8).compactMap { claim(&s, day: $0) }
        XCTAssertEqual(paid, [100, 150, 200, 250, 300, 400, 750, 100])
        XCTAssertEqual(s.dailyTrail?.streak, 8)
        XCTAssertEqual(s.dailyTrail?.rests, 1, "day 7 earns a rest day")
    }

    func testMissedDayBreaksWithoutRest() {
        var s = GameState(createdAt: date(1))
        _ = claim(&s, day: 1); _ = claim(&s, day: 2)
        XCTAssertEqual(engine.visibleStreak(s, now: date(4), calendar: calendar), 0)
        XCTAssertEqual(claim(&s, day: 4), 100)
        XCTAssertEqual(s.dailyTrail?.streak, 1)
        XCTAssertEqual(s.dailyTrail?.best, 2)
    }

    func testRestDayBridgesOneMissedDay() {
        var s = GameState(createdAt: date(1))
        for d in 1...7 { _ = claim(&s, day: d) }
        XCTAssertEqual(engine.dailyTrailStatus(stepsToday: 0, state: s, now: date(9), calendar: calendar),
                       .walking(stepsLeft: 2_000, reward: 100, streakAtRisk: true))
        XCTAssertEqual(claim(&s, day: 9), 100, "day 8 of the streak, after a rest day")
        XCTAssertEqual(s.dailyTrail?.streak, 8)
        XCTAssertEqual(s.dailyTrail?.rests, 0)
        // A second miss right after has no rest left.
        XCTAssertEqual(claim(&s, day: 11), 100)
        XCTAssertEqual(s.dailyTrail?.streak, 1)
    }

    func testTwoMissedDaysBreakEvenWithRest() {
        var s = GameState(createdAt: date(1))
        for d in 1...7 { _ = claim(&s, day: d) }
        _ = claim(&s, day: 10)
        XCTAssertEqual(s.dailyTrail?.streak, 1)
        XCTAssertEqual(s.dailyTrail?.rests, 1, "unused rest is kept")
    }

    func testMilestoneBonus() {
        let r = DailyTrailBalance()
        XCTAssertEqual(r.reward(forStreakDay: 30), r.rewards[1] + 2_000)
        XCTAssertEqual(r.reward(forStreakDay: 0), 0)
    }

    func testOldSavesDecodeWithoutTrail() throws {
        let s = GameState(createdAt: date(1))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
        json.removeValue(forKey: "dailyTrail")
        let back = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(back.dailyTrail)
    }
}

final class ReminderTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var engine = GameEngine(balance: .standard, calendar: calendar)

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func planner(_ tweak: (inout ReminderSettings) -> Void = { _ in }) -> ReminderPlanner {
        var s = ReminderSettings()
        s.enabled = true
        tweak(&s)
        return ReminderPlanner(settings: s, calendar: calendar)
    }

    func started() -> GameState {
        var state = GameState(createdAt: date(1, 9))
        engine.pickStarter(pattern: 0, state: &state, now: date(1, 9))
        return state
    }

    func testOffByDefault() {
        XCTAssertFalse(ReminderSettings().enabled)
        let p = ReminderPlanner(settings: ReminderSettings(), calendar: calendar)
        XCTAssertTrue(p.plan(state: started(), engine: engine, stepsToday: 0, now: date(1, 10), names: { $0 }).isEmpty)
    }

    func testQuietHours() {
        let s = ReminderSettings()
        XCTAssertTrue(s.isQuiet(date(1, 23)))
        XCTAssertTrue(s.isQuiet(date(1, 3)))
        XCTAssertFalse(s.isQuiet(date(1, 8)))
        XCTAssertFalse(s.isQuiet(date(1, 20, 59)))
        XCTAssertEqual(s.outsideQuietHours(date(1, 23), calendar: calendar), date(2, 8))
        XCTAssertEqual(s.outsideQuietHours(date(2, 3), calendar: calendar), date(2, 8))
        XCTAssertEqual(s.outsideQuietHours(date(2, 14), calendar: calendar), date(2, 14))
    }

    func testEggAlmostReady() {
        var state = started()
        state.eggs[0].steps = state.eggs[0].stepsRequired - 100
        let r = planner().plan(state: state, engine: engine, stepsToday: 0, now: date(1, 23), names: { $0 })
        let egg = r.first { $0.kind == .eggAlmost }
        XCTAssertNotNil(egg)
        XCTAssertEqual(egg?.at, date(2, 8), "night-time reminders wait for morning")
        XCTAssertTrue(planner { $0.eggs = false }.plan(state: state, engine: engine, stepsToday: 0, now: date(1, 12), names: { $0 })
            .allSatisfy { $0.kind != .eggAlmost })
    }

    func testNudgesSkipTodayOnceWalked() {
        let state = started()
        let lazy = planner().plan(state: state, engine: engine, stepsToday: 100, now: date(1, 10), names: { $0 })
            .filter { $0.kind == .nudge }
        XCTAssertEqual(lazy.count, 7)
        XCTAssertEqual(lazy.first?.at, date(1, 18))
        let walked = planner().plan(state: state, engine: engine, stepsToday: 3_000, now: date(1, 10), names: { $0 })
            .filter { $0.kind == .nudge }
        XCTAssertEqual(walked.count, 6)
        XCTAssertEqual(walked.first?.at, date(2, 18))
        // After the nudge hour, today's is skipped too.
        XCTAssertEqual(planner().plan(state: state, engine: engine, stepsToday: 0, now: date(1, 19), names: { $0 })
            .filter { $0.kind == .nudge }.first?.at, date(2, 18))
    }

    func testNudgeIdsAreStablePerDay() {
        let state = started()
        let a = planner().plan(state: state, engine: engine, stepsToday: 0, now: date(1, 10), names: { $0 }).map(\.id)
        let b = planner().plan(state: state, engine: engine, stepsToday: 50, now: date(1, 11), names: { $0 }).map(\.id)
        XCTAssertEqual(a, b)
        XCTAssertEqual(Set(a).count, a.count)
    }

    func testTripBack() {
        var state = started()
        let kin = engine.devGive("fox", state: &state, now: date(1, 9))
        state.expeditions = [Expedition(id: UUID(), kinID: kin.id, length: .short, stepsRequired: 10, steps: 10, startedAt: date(1, 9))]
        let r = planner().plan(state: state, engine: engine, stepsToday: 0, now: date(1, 12), names: { $0 == "fox" ? "Fox" : $0 })
        XCTAssertEqual(r.first { $0.kind == .tripBack }?.title, "Fox is home!")
    }
}
