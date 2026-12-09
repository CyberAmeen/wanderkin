import Foundation

/// What the Home Screen and Lock Screen widgets show. The app writes it (plus a picture of the walking buddy)
/// into the shared App Group folder whenever steps are counted; the widget only reads it.
/// Compiled into both the app and the widget extension, so it can't use the game's Core types.
struct WidgetSnapshot: Codable, Equatable {
    struct EggInfo: Codable, Equatable {
        var title: String
        var progress: Double
        var stepsLeft: Int
    }

    var buddyName: String?
    /// e.g. "Grown Fire Fox".
    var buddyDetail: String?
    var stepsToday: Int
    /// Day the steps belong to (yyyy-MM-dd, local). The widget shows 0 once the day has moved on.
    var day: String
    var dailyGoal: Int
    var egg: EggInfo?
    var streak: Int
    /// The Daily Trail reward is waiting to be claimed.
    var trailReady: Bool
    var tripsBack: Int
    var updatedAt: Date
    /// Night palette (Night Atlas) is on.
    var isNight: Bool

    static let appGroup = "group.com.cyberameen.wanderkin"
    static let fileName = "widget.json"
    static let buddyImageName = "buddy.png"

    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static func load() -> WidgetSnapshot? {
        guard let url = folder?.appendingPathComponent(fileName), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Writes the snapshot; returns false if nothing changed (or the App Group isn't available).
    @discardableResult
    func save() -> Bool {
        guard let url = Self.folder?.appendingPathComponent(Self.fileName) else { return false }
        if var old = Self.load() {
            old.updatedAt = updatedAt
            if old == self { return false }
        }
        guard let data = try? JSONEncoder().encode(self) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    static var buddyImageURL: URL? { folder?.appendingPathComponent(buddyImageName) }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Steps to show now: today's count, or 0 if the snapshot is from an earlier day.
    func steps(at now: Date) -> Int { day == Self.dayKey(now) ? stepsToday : 0 }

    static let placeholder = WidgetSnapshot(
        buddyName: "Ember", buddyDetail: "Grown Fire Fox", stepsToday: 6_420, day: dayKey(Date()), dailyGoal: 10_000,
        egg: EggInfo(title: "Gift egg", progress: 0.72, stepsLeft: 840), streak: 5, trailReady: false, tripsBack: 1,
        updatedAt: Date(), isNight: false)
}
