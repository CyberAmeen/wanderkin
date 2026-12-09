import Foundation

/// Real-sky events that nudge morph odds (design doc: "Proposed specs: sky events", behind the flag `skyEvents`).
/// Pure math, no network: the moon comes from a fixed reference new moon, meteor showers from their yearly
/// peak dates, and solar eclipses from a list the server can update.
public enum SkyEventKind: String, Codable, CaseIterable {
    case fullMoon, newMoon, meteorShower, solarEclipse

    public var title: String {
        switch self {
        case .fullMoon: return "Full Moon"
        case .newMoon: return "New Moon"
        case .meteorShower: return "Meteor Shower"
        case .solarEclipse: return "Solar Eclipse"
        }
    }

    /// Which morph it favors, and by how much.
    public var morph: Morph {
        switch self {
        case .fullMoon: return .cloud
        case .newMoon: return .shadow
        case .meteorShower, .solarEclipse: return .starlit
        }
    }

    public var multiplier: Double {
        switch self {
        case .fullMoon, .newMoon: return 2
        case .meteorShower: return 3
        case .solarEclipse: return 5
        }
    }

    public var blurb: String {
        switch self {
        case .fullMoon: return "Cloud Wanderkin are twice as likely tonight."
        case .newMoon: return "Shadow Wanderkin are twice as likely in the dark of the moon."
        case .meteorShower: return "Falling stars: Starlit Eclipses are three times as likely."
        case .solarEclipse: return "The sun goes dark: Starlit Eclipses are five times as likely."
        }
    }
}

/// Morph odds multipliers in force right now. When events overlap, each morph takes the highest one.
public struct SkyBoost: Equatable {
    public var shadow = 1.0
    public var cloud = 1.0
    public var starlit = 1.0
    public static let none = SkyBoost()
    public init(shadow: Double = 1, cloud: Double = 1, starlit: Double = 1) {
        self.shadow = shadow; self.cloud = cloud; self.starlit = starlit
    }
}

public struct SkyEvent: Equatable {
    public var kind: SkyEventKind
    public var starts: Date
}

public enum SkyCalendar {
    public static let synodicMonth = 29.530588853
    /// Reference new moon: 2000-01-06 18:14 UTC.
    public static let referenceNewMoon = Date(timeIntervalSince1970: 947_182_440)
    /// Meteor shower peaks (month, day): Quadrantids, Lyrids, Eta Aquariids, Perseids, Orionids, Leonids, Geminids.
    public static let meteorPeaks: [(Int, Int)] = [(1, 3), (4, 22), (5, 6), (8, 12), (10, 21), (11, 17), (12, 13)]
    /// Shipped default; the server's live config can replace it.
    public static let defaultEclipses: [Date] = [utcDate(2027, 8, 2)]

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func utcDate(_ y: Int, _ m: Int, _ d: Int) -> Date {
        utc.date(from: DateComponents(year: y, month: m, day: d))!
    }

    /// Days since the last new moon, 0..<29.53.
    public static func moonAge(at date: Date) -> Double {
        let days = date.timeIntervalSince(referenceNewMoon) / 86_400
        let age = days.truncatingRemainder(dividingBy: synodicMonth)
        return age < 0 ? age + synodicMonth : age
    }

    /// 0 = new, 0.5 = full, back to 1.
    public static func moonPhase(at date: Date) -> Double { moonAge(at: date) / synodicMonth }

    /// Lit fraction of the moon's face, 0...1.
    public static func moonIllumination(at date: Date) -> Double {
        (1 - cos(2 * .pi * moonPhase(at: date))) / 2
    }

    public static func activeKinds(at date: Date, eclipses: [Date] = defaultEclipses) -> [SkyEventKind] {
        var kinds: [SkyEventKind] = []
        let age = moonAge(at: date)
        if age >= 13.8 && age <= 15.8 { kinds.append(.fullMoon) }
        if age >= 28.5 || age <= 1.0 { kinds.append(.newMoon) }
        if inMeteorWindow(date) { kinds.append(.meteorShower) }
        let day = utc.startOfDay(for: date)
        if eclipses.contains(where: { utc.startOfDay(for: $0) == day }) { kinds.append(.solarEclipse) }
        return kinds
    }

    /// The UTC calendar day of a peak, the day before or the day after.
    static func inMeteorWindow(_ date: Date) -> Bool {
        let day = utc.startOfDay(for: date)
        let year = utc.component(.year, from: date)
        for y in [year - 1, year, year + 1] {
            for (m, d) in meteorPeaks {
                let peak = utcDate(y, m, d)
                let diff = day.timeIntervalSince(peak) / 86_400
                if abs(diff) <= 1.0001 { return true }
            }
        }
        return false
    }

    public static func boost(at date: Date, eclipses: [Date] = defaultEclipses) -> SkyBoost {
        var b = SkyBoost()
        for k in activeKinds(at: date, eclipses: eclipses) {
            switch k.morph {
            case .shadow: b.shadow = max(b.shadow, k.multiplier)
            case .cloud: b.cloud = max(b.cloud, k.multiplier)
            case .starlit: b.starlit = max(b.starlit, k.multiplier)
            }
        }
        return b
    }

    /// The next `count` events that start after `date` (an event already running is not listed again).
    /// Scans hour by hour, so starts are accurate to the hour.
    public static func upcoming(after date: Date, count: Int = 3, eclipses: [Date] = defaultEclipses,
                                horizonDays: Int = 120) -> [SkyEvent] {
        var found: [SkyEvent] = []
        var previous = Set(activeKinds(at: date, eclipses: eclipses))
        let start = date.timeIntervalSince1970 - date.timeIntervalSince1970.truncatingRemainder(dividingBy: 3600)
        for h in 1...(horizonDays * 24) {
            let t = Date(timeIntervalSince1970: start + Double(h) * 3600)
            let now = Set(activeKinds(at: t, eclipses: eclipses))
            for k in SkyEventKind.allCases where now.contains(k) && !previous.contains(k) {
                found.append(SkyEvent(kind: k, starts: t))
                if found.count == count { return found }
            }
            previous = now
        }
        return found
    }
}
