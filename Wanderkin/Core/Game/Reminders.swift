import Foundation

/// Which local notifications the game wants, worked out from the game state (pure logic; the app schedules them).
/// Everything is opt-in (the player turns reminders on), each kind can be switched off, and nothing ever
/// fires during quiet hours: a reminder due then waits until quiet hours end.
public struct ReminderSettings: Codable, Equatable {
    public var enabled = false
    public var eggs = true
    public var trips = true
    public var dailyNudge = true
    /// Local hour (0-23) for the daily walk nudge.
    public var nudgeHour = 18
    /// Quiet hours, local: from `quietStart`:00 to `quietEnd`:00 (wraps past midnight).
    public var quietStart = 21
    public var quietEnd = 8
    public init() {}

    /// True if `date` falls inside quiet hours.
    public func isQuiet(_ date: Date, calendar: Calendar = .current) -> Bool {
        let h = calendar.component(.hour, from: date)
        if quietStart == quietEnd { return false }
        return quietStart < quietEnd ? (h >= quietStart && h < quietEnd) : (h >= quietStart || h < quietEnd)
    }

    /// `date`, or the end of quiet hours if `date` falls inside them.
    public func outsideQuietHours(_ date: Date, calendar: Calendar = .current) -> Date {
        guard isQuiet(date, calendar: calendar) else { return date }
        var day = calendar.startOfDay(for: date)
        if calendar.component(.hour, from: date) >= quietEnd, quietStart > quietEnd {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        }
        return calendar.date(bySettingHour: quietEnd, minute: 0, second: 0, of: day) ?? date
    }
}

public struct PlannedReminder: Equatable {
    public enum Kind: String { case eggAlmost, eggHatched, tripBack, nudge }
    /// Stable id: the app never sends the same id twice (and replaces pending ones with the same id).
    public var id: String
    public var kind: Kind
    public var title: String
    public var body: String
    /// When to show it (nil = as soon as possible, outside quiet hours).
    public var at: Date
}

public struct ReminderPlanner {
    public var settings: ReminderSettings
    public var calendar: Calendar
    /// Eggs at or past this share of their steps count as "almost ready".
    public var almostShare = 0.85
    /// Days of nudges kept scheduled ahead.
    public var nudgeDays = 7

    public init(settings: ReminderSettings, calendar: Calendar = .current) {
        self.settings = settings
        self.calendar = calendar
    }

    /// Reminders for the state right now. `names` turns a species id into its display name.
    public func plan(state: GameState, engine: GameEngine, stepsToday: Int, now: Date,
                     names: (String) -> String) -> [PlannedReminder] {
        guard settings.enabled else { return [] }
        let soon = settings.outsideQuietHours(now, calendar: calendar)
        var out: [PlannedReminder] = []
        let buddy = state.buddy.map { $0.name ?? names($0.species) }

        if settings.eggs {
            for egg in state.eggs where !egg.isReady && egg.progress >= almostShare {
                out.append(PlannedReminder(
                    id: "egg-almost-\(egg.id.uuidString)", kind: .eggAlmost,
                    title: "Your egg is wobbling!",
                    body: "Only \(egg.stepsLeft.formatted()) steps to go. A short walk could hatch it.", at: soon))
            }
        }
        if settings.trips {
            for trip in state.expeditions ?? [] where trip.isBack {
                let kin = state.kin.first { $0.id == trip.kinID }
                let who = kin.map { $0.name ?? names($0.species) } ?? "Your Wanderkin"
                out.append(PlannedReminder(
                    id: "trip-back-\(trip.id.uuidString)", kind: .tripBack,
                    title: "\(who) is home!", body: "Back from a \(trip.length.title.lowercased()) with something for you.", at: soon))
            }
        }
        if settings.dailyNudge {
            let status = engine.dailyTrailStatus(stepsToday: stepsToday, state: state, now: now, calendar: calendar)
            let streak = engine.visibleStreak(state, now: now, calendar: calendar)
            let walkedToday: Bool = { if case .walking = status { return false } else { return true } }()
            for offset in 0..<nudgeDays {
                guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                      var at = calendar.date(bySettingHour: settings.nudgeHour, minute: 0, second: 0, of: day) else { continue }
                if offset == 0 && (walkedToday || at <= now) { continue }
                at = settings.outsideQuietHours(at, calendar: calendar)
                let who = buddy ?? "Your Wanderkin"
                let body: String
                if offset == 0, case let .walking(left, reward, atRisk) = status {
                    body = atRisk
                        ? "\(left.formatted()) more steps keeps your \(streak)-day trail going (+\(reward) steps)."
                        : "\(left.formatted()) more steps and today's trail reward (+\(reward)) is yours."
                } else {
                    body = "A walk today earns your Daily Trail reward."
                }
                out.append(PlannedReminder(id: "nudge-\(DayKey.of(day, calendar: calendar))", kind: .nudge,
                                           title: "\(who) wants a walk", body: body, at: at))
            }
        }
        return out
    }

    /// A notification for something that just happened in the background (a hatch).
    public func hatched(_ kin: Wanderkin, names: (String) -> String, now: Date) -> PlannedReminder? {
        guard settings.enabled, settings.eggs else { return nil }
        return PlannedReminder(id: "egg-hatched-\(kin.id.uuidString)", kind: .eggHatched,
                               title: "Something hatched!", body: "Come see who it is.",
                               at: settings.outsideQuietHours(now, calendar: calendar))
    }
}
