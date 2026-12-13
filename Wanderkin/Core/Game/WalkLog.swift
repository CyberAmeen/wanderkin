import Foundation

/// A small record of when you walked: steps per day, split by hour of the day.
/// Feeds the Wanderer Passport (10K days, Early Bird, Night Owl), the Buddy Diary ("we walked most in the
/// evening") and Field Notes. Only real walked steps count, never the walking-party bonus.
///
/// Steps arrive in batches ("N steps between A and B"). A batch is spread evenly over the time it covers.
/// A batch longer than `maxHourlySpan` (the app was closed for a while) still lands on the right days, but
/// isn't credited to particular hours, so a morning app open never fakes an Early Bird walk.
public struct WalkLog: Codable, Equatable {
    public struct Day: Codable, Equatable {
        public var steps: Int = 0
        /// Steps per local hour (24 slots). Only filled from short batches (see above).
        public var hours: [Int] = Array(repeating: 0, count: 24)
        public init() {}

        public func steps(inHours range: ClosedRange<Int>) -> Int {
            range.reduce(0) { $0 + (hours.indices.contains($1) ? hours[$1] : 0) }
        }

        /// The part of the day with the most steps (nil when no hours are known).
        public var peak: PartOfDay? {
            var best: (part: PartOfDay, steps: Int)?
            for part in PartOfDay.allCases {
                let total = part.hours.reduce(0) { sum, h in sum + hours[h] }
                if total > (best?.steps ?? 0) { best = (part, total) }
            }
            return best?.part
        }
    }

    public enum PartOfDay: String, Codable, CaseIterable {
        case earlyMorning, morning, afternoon, evening, night
        public var hours: [Int] {
            switch self {
            case .earlyMorning: return [4, 5, 6]
            case .morning: return [7, 8, 9, 10, 11]
            case .afternoon: return [12, 13, 14, 15, 16]
            case .evening: return [17, 18, 19, 20]
            case .night: return [21, 22, 23, 0, 1, 2, 3]
            }
        }
    }

    /// Day key (yyyy-MM-dd, local) → that day's walking.
    public var days: [String: Day] = [:]
    /// Most steps ever walked in one day.
    public var bestDay: Int = 0
    public init() {}

    /// Keep this many days (the diary and passport only look back a few weeks).
    public static let keepDays = 45
    public static let maxHourlySpan: TimeInterval = 2 * 3600

    public func day(_ key: String) -> Day { days[key] ?? Day() }

    /// Add `n` walked steps covering `start...end`.
    public mutating func add(_ n: Int, from start: Date?, to end: Date, calendar: Calendar) {
        guard n > 0 else { return }
        let start = min(start ?? end, end)
        let span = end.timeIntervalSince(start)
        if span <= 0 {
            credit(n, at: end, hourly: true, calendar: calendar)
        } else {
            // Walk the span hour by hour, giving each slice its share of the steps.
            let hourly = span <= Self.maxHourlySpan
            var t = start
            var given = 0
            var guardCount = 0
            while t < end && guardCount < 24 * 8 {
                guardCount += 1
                let nextHour = calendar.dateInterval(of: .hour, for: t)?.end ?? end
                let sliceEnd = min(nextHour, end)
                let share = sliceEnd >= end ? n - given
                                            : Int((Double(n) * sliceEnd.timeIntervalSince(t) / span).rounded())
                if share > 0 { credit(share, at: t, hourly: hourly, calendar: calendar) }
                given += max(0, share)
                t = sliceEnd
            }
            if given < n { credit(n - given, at: end, hourly: hourly, calendar: calendar) }
        }
        trim(now: end, calendar: calendar)
    }

    private mutating func credit(_ n: Int, at date: Date, hourly: Bool, calendar: Calendar) {
        let key = DayKey.of(date, calendar: calendar)
        var d = days[key] ?? Day()
        d.steps += n
        if hourly {
            let h = calendar.component(.hour, from: date)
            if d.hours.indices.contains(h) { d.hours[h] += n }
        }
        days[key] = d
        bestDay = max(bestDay, d.steps)
    }

    private mutating func trim(now: Date, calendar: Calendar) {
        guard days.count > Self.keepDays else { return }
        let old = days.keys.filter { (DayKey.daysBetween($0, and: now, calendar: calendar) ?? 0) >= Self.keepDays }
        for k in old { days.removeValue(forKey: k) }
    }
}

extension GameEngine {
    /// Record walked steps in the walk log (called from `addSteps`).
    func recordWalk(_ n: Int, from start: Date?, to end: Date, state: inout GameState) {
        guard n > 0 else { return }
        var log = state.walkLog ?? WalkLog()
        log.add(n, from: start, to: end, calendar: calendar)
        state.walkLog = log
    }
}
