import Foundation

/// Server-switched content (design doc: "Monthly live events from the server"): events and egg rotations
/// are turned on by config, with no App Store update. The app ships a default config in Data/live.json;
/// once the backend exists, a fresher copy is fetched and cached.
public struct LiveConfig: Codable, Equatable {
    public struct Event: Codable, Equatable, Identifiable {
        public var id: String
        public var title: String
        public var blurb: String
        public var starts: Date
        public var ends: Date
        /// Egg rotation: while the event runs, gift eggs hatch from this list instead of the commons.
        public var eggRotation: [String]?

        public func isActive(at date: Date) -> Bool { date >= starts && date < ends }
    }

    public var version: Int
    public var events: [Event]
    /// Feature switches flipped from the server, e.g. "skyEvents". Missing = off.
    public var flags: [String: Bool]?
    /// Solar eclipse dates (UTC days) for sky events; nil = the app's built-in list.
    public var solarEclipses: [Date]?
    /// Great Migration goals, one per UTC month.
    public var migrations: [Migration]?

    public init(version: Int = 1, events: [Event] = [], flags: [String: Bool]? = nil, solarEclipses: [Date]? = nil) {
        self.version = version
        self.events = events
        self.flags = flags
        self.solarEclipses = solarEclipses
    }

    public func isOn(_ flag: String) -> Bool { flags?[flag] ?? false }

    /// Sky event odds right now, or no boost while the `skyEvents` flag is off.
    public func skyBoost(at date: Date) -> SkyBoost {
        isOn("skyEvents") ? SkyCalendar.boost(at: date, eclipses: eclipses) : .none
    }

    public var eclipses: [Date] { solarEclipses ?? SkyCalendar.defaultEclipses }

    public func activeEvents(at date: Date) -> [Event] { events.filter { $0.isActive(at: date) } }

    /// What a gift egg can hatch right now: the newest active rotation, else the default commons.
    public func hatchPool(at date: Date, default pool: [String]) -> [String] {
        let rotation = activeEvents(at: date).sorted { $0.starts > $1.starts }.lazy.compactMap(\.eggRotation)
            .first { !$0.isEmpty }
        return rotation ?? pool
    }

    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public static func load(from data: Data) throws -> LiveConfig { try decoder.decode(LiveConfig.self, from: data) }
}
