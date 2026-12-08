import FirebaseCore
import FirebaseRemoteConfig
import Foundation

/// The online side of the game, on Firebase (Amin's pick, Dec 8 2026).
///
/// Everything here is optional: until the Firebase project's GoogleService-Info.plist is added to the app,
/// `isConfigured` is false and the game runs fully offline as before.
/// Built so far: Remote Config for live events. Coming next: Sign in with Apple, server-owned
/// Wanderkin and trades, friends and walking parties.
enum Backend {
    static var isConfigured: Bool {
        Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil
    }

    /// Call once at launch.
    static func start() {
        guard isConfigured, FirebaseApp.app() == nil else { return }
        FirebaseApp.configure()
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 3600 // events change monthly; hourly checks are plenty
        RemoteConfig.remoteConfig().configSettings = settings
    }

    /// Remote Config key holding the live-events JSON (same format as Data/live.json).
    static let liveConfigKey = "live_config"

    /// Fetch the latest live events. Returns nil when offline, not configured, or nothing newer.
    static func fetchLiveConfig() async -> LiveConfig? {
        guard isConfigured, FirebaseApp.app() != nil else { return nil }
        let rc = RemoteConfig.remoteConfig()
        do {
            _ = try await rc.fetchAndActivate()
        } catch {
            return nil
        }
        let data = rc.configValue(forKey: liveConfigKey).dataValue
        guard !data.isEmpty else { return nil }
        return try? LiveConfig.load(from: data)
    }
}
