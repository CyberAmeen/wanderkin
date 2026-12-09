import CryptoKit
import FirebaseAuth
import FirebaseCore
import FirebaseFunctions
import FirebaseRemoteConfig
import Foundation

/// The online side of the game, on Firebase (Amin's pick, Dec 8 2026).
///
/// Everything here is optional: until the Firebase project's GoogleService-Info.plist is added to the app,
/// `isConfigured` is false and the game runs fully offline as before.
/// Built so far: Remote Config for live events, Sign in with Apple, step sync and registering each
/// hatched Wanderkin (the server owns them). Coming next: trades, friends and walking parties online.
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

    // MARK: Sign in with Apple

    /// The signed-in Wanderer's id, or nil.
    static var currentUID: String? {
        guard isConfigured, FirebaseApp.app() != nil else { return nil }
        return Auth.auth().currentUser?.uid
    }

    /// A fresh random nonce. Apple gets its SHA-256; Firebase gets the raw value to check Apple's token.
    static func makeNonce() -> (raw: String, hashed: String) {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var gen = SystemRandomNumberGenerator()
        let raw = String((0..<32).map { _ in chars[Int(gen.next() % UInt64(chars.count))] })
        let hashed = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        return (raw, hashed)
    }

    /// Finish Sign in with Apple: hand Apple's identity token to Firebase. Returns the Wanderer's id.
    static func signIn(appleIDToken: String, rawNonce: String, fullName: PersonNameComponents?) async throws -> String {
        let credential = OAuthProvider.appleCredential(withIDToken: appleIDToken, rawNonce: rawNonce, fullName: fullName)
        return try await Auth.auth().signIn(with: credential).user.uid
    }

    static func signOut() { try? Auth.auth().signOut() }

    // MARK: Server calls (Cloud Functions in backend/functions/src/index.ts)

    /// Send walked steps. The server clamps impossible jumps. Returns how many it accepted.
    static func syncSteps(_ steps: Int, from: Date, to: Date) async throws -> Int {
        let result = try await Functions.functions().httpsCallable("syncSteps").call([
            "steps": steps,
            "from": Int(from.timeIntervalSince1970 * 1000),
            "to": Int(to.timeIntervalSince1970 * 1000),
        ])
        return ((result.data as? [String: Any])?["accepted"] as? NSNumber)?.intValue ?? 0
    }

    /// Register hatched Wanderkin (sent in batches of 50). Returns accepted ids and refused ids with reasons.
    static func registerKin(_ uploads: [[String: Any]]) async throws -> (accepted: [String], refused: [String: String]) {
        var accepted: [String] = []
        var refused: [String: String] = [:]
        var start = 0
        while start < uploads.count {
            let batch = Array(uploads[start..<min(start + 50, uploads.count)])
            start += 50
            let result = try await Functions.functions().httpsCallable("registerKin").call(["kin": batch])
            let data = result.data as? [String: Any] ?? [:]
            accepted += data["accepted"] as? [String] ?? []
            for r in data["refused"] as? [[String: Any]] ?? [] {
                if let id = r["id"] as? String { refused[id] = r["reason"] as? String ?? "refused" }
            }
        }
        return (accepted, refused)
    }

    // MARK: Friends

    /// Reserve (or fetch) this Wanderer's friend code, keeping the offline one if it's free.
    static func friendCode(preferred: String?) async throws -> (code: String, name: String) {
        let result = try await Functions.functions().httpsCallable("myFriendCode").call(["preferred": preferred ?? ""])
        let d = result.data as? [String: Any] ?? [:]
        return (d["code"] as? String ?? "", d["name"] as? String ?? "")
    }

    static func addFriend(code: String) async throws -> Friend {
        let result = try await Functions.functions().httpsCallable("addFriend").call(["code": code])
        let d = result.data as? [String: Any] ?? [:]
        return Friend(code: d["code"] as? String ?? code, name: d["name"] as? String ?? "A Wanderer",
                      addedAt: Date(), uid: d["uid"] as? String)
    }

    static func friends() async throws -> [Friend] {
        let result = try await Functions.functions().httpsCallable("myFriends").call()
        let list = (result.data as? [String: Any])?["friends"] as? [[String: Any]] ?? []
        return list.compactMap { d in
            guard let uid = d["uid"] as? String else { return nil }
            let since = (d["since"] as? NSNumber)?.doubleValue ?? 0
            return Friend(code: d["code"] as? String ?? "", name: d["name"] as? String ?? "A Wanderer",
                          addedAt: Date(timeIntervalSince1970: since / 1000), uid: uid)
        }
    }

    static func removeFriend(uid: String) async throws {
        _ = try await Functions.functions().httpsCallable("removeFriend").call(["uid": uid])
    }
}
