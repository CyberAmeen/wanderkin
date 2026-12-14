import BackgroundTasks
import Foundation
import UIKit
import UserNotifications
import WidgetKit

/// Daily Trail, reminders (local notifications) and widgets: the parts of the game that bring you back.
extension GameStore {
    // MARK: Daily Trail

    var dailyTrailStatus: DailyTrailStatus {
        engine.dailyTrailStatus(stepsToday: stepsToday, state: state, now: Date())
    }

    var dailyTrailStreak: Int { engine.visibleStreak(state, now: Date()) }

    /// Claim today's Daily Trail reward. Returns the steps added, or nil if it isn't ready.
    @discardableResult
    func claimDailyTrail() -> Int? {
        var s = state
        guard let paid = engine.claimDailyTrail(stepsToday: stepsToday, state: &s, now: Date()) else { return nil }
        replaceState(s)
        Feedback.play(.rarityReveal)
        Task { await Reminders.shared.reschedule(store: self) }
        return paid
    }

    // MARK: Widgets

    /// Writes what the widgets show and asks WidgetKit to redraw them if anything changed. Cheap: called after saves.
    func updateWidgets() {
        guard !DemoMode.isOn || DemoMode.flags.contains("widgets") else { return }
        let now = Date()
        let buddy = state.buddy
        let egg = state.eggs.max { $0.progress < $1.progress }
        let trailReady: Bool = { if case .ready = dailyTrailStatus { return true } else { return false } }()
        let snap = WidgetSnapshot(
            buddyName: buddy.map { $0.name ?? CreatureLibrary.displayName(for: $0.species) },
            buddyDetail: buddy.map { "\($0.stage(engine.balance).title) \(CreatureLibrary.title(for: $0))" },
            stepsToday: stepsToday, day: WidgetSnapshot.dayKey(now), dailyGoal: 10_000,
            egg: egg.map { .init(title: Self.eggTitle($0), progress: $0.progress, stepsLeft: $0.stepsLeft) },
            streak: dailyTrailStreak, trailReady: trailReady,
            tripsBack: (state.expeditions ?? []).filter(\.isBack).count,
            updatedAt: now, isNight: Theme.at(now).isAtlas)
        let imageChanged = writeBuddyImage(buddy)
        if snap.save() || imageChanged { WidgetCenter.shared.reloadAllTimelines() }
    }

    static func eggTitle(_ egg: Egg) -> String {
        switch egg.kind {
        case .gift: return "Gift egg"
        case .starter: return "Mystery egg"
        case .pairing: return "Pairing egg"
        }
    }

    /// Renders the buddy's still picture into the App Group folder when the buddy (or its look) changes.
    private func writeBuddyImage(_ buddy: Wanderkin?) -> Bool {
        guard let url = WidgetSnapshot.buddyImageURL else { return false }
        let key = buddy.map { "\($0.id)-\($0.species)-\($0.morph?.rawValue ?? "")-\($0.coat ?? "")" } ?? "none"
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "widgetBuddyKey") == key, FileManager.default.fileExists(atPath: url.path) || buddy == nil {
            return false
        }
        if let buddy, let img = CreatureThumbnail.image(species: buddy.species, morph: buddy.morph, coat: buddy.coat),
           let data = img.pngData() {
            try? data.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        defaults.set(key, forKey: "widgetBuddyKey")
        return true
    }

    // MARK: Background refresh

    static let refreshTaskID = "com.cyberameen.wanderkin.refresh"

    /// Asks iOS to wake the game now and then (it decides when) to count steps, hatch eggs and send reminders.
    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 45 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// One background wake: count steps, tell the player about hatches, refresh widgets and reminders.
    func backgroundRefresh() async {
        Self.scheduleBackgroundRefresh()
        let before = Set(state.kin.map(\.id))
        await refresh()
        let hatched = state.kin.filter { !before.contains($0.id) }
        await Reminders.shared.notifyHatches(hatched, store: self)
        updateWidgets()
        await Reminders.shared.reschedule(store: self)
    }
}

/// Local notifications. Off until the player turns them on (which asks iOS for permission).
@MainActor
final class Reminders {
    static let shared = Reminders()
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let sentKey = "remindersSent"
    private let settingsKey = "reminderSettings"

    var settings: ReminderSettings {
        get {
            guard let data = defaults.data(forKey: settingsKey),
                  let s = try? JSONDecoder().decode(ReminderSettings.self, from: data) else { return ReminderSettings() }
            return s
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: settingsKey) }
    }

    /// Turn reminders on: asks iOS for permission the first time. Returns false if the player said no.
    func enable() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        var s = settings
        s.enabled = granted
        settings = s
        return granted
    }

    func disable() {
        var s = settings
        s.enabled = false
        settings = s
        center.removeAllPendingNotificationRequests()
    }

    /// True if iOS permission was turned off in Settings after the player said yes.
    func permissionDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    /// Replace pending reminders with the current plan. One-off reminders (egg, trip) are never sent twice.
    func reschedule(store: GameStore) async {
        let planner = ReminderPlanner(settings: settings)
        guard settings.enabled, !DemoMode.isOn else { center.removeAllPendingNotificationRequests(); return }
        let plan = planner.plan(state: store.state, engine: store.engine, stepsToday: store.stepsToday, now: Date(),
                                names: CreatureLibrary.displayName(for:))
        let sent = Set(defaults.stringArray(forKey: sentKey) ?? [])
        let wanted = plan.filter { $0.kind == .nudge || !sent.contains($0.id) }
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { id in !wanted.contains { $0.id == id } })
        for r in wanted { await add(r) }
        remember(wanted.filter { $0.kind != .nudge }.map(\.id))
    }

    func notifyHatches(_ kin: [Wanderkin], store: GameStore) async {
        let planner = ReminderPlanner(settings: settings)
        let items = kin.compactMap { planner.hatched($0, names: CreatureLibrary.displayName(for:), now: Date()) }
        for r in items { await add(r) }
        remember(items.map(\.id))
    }

    private func add(_ r: PlannedReminder) async {
        let content = UNMutableNotificationContent()
        content.title = r.title
        content.body = r.body
        content.sound = .default
        content.threadIdentifier = r.kind.rawValue
        let delay = r.at.timeIntervalSinceNow
        let trigger: UNNotificationTrigger = delay > 5
            ? UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: r.at), repeats: false)
            : UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
    }

    private func remember(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        // Keep the list short: the newest 300 ids are plenty to avoid repeats.
        let all = (defaults.stringArray(forKey: sentKey) ?? []) + ids
        defaults.set(Array(all.suffix(300)), forKey: sentKey)
    }
}
