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

    /// Delete the online account: revoke Apple's sign-in for this app (Apple requires it; needs a fresh
    /// authorization code from signing in again), then the server removes everything and the sign-in itself.
    /// Returns false if Apple's revoke didn't go through (the account is still deleted).
    static func deleteAccount(appleAuthorizationCode: String?) async throws -> Bool {
        var revoked = false
        if let code = appleAuthorizationCode {
            do { try await Auth.auth().revokeToken(withAuthorizationCode: code); revoked = true } catch { revoked = false }
        }
        _ = try await call("deleteAccount")
        try? Auth.auth().signOut()
        return revoked
    }

    // MARK: Server calls (Cloud Functions in backend/functions/src/index.ts)

    /// Send walked steps. The server clamps impossible jumps. Returns how many it accepted.
    static func syncSteps(_ steps: Int, from: Date, to: Date) async throws -> Int {
        let result = try await callable("syncSteps").call([
            "steps": steps,
            "from": Int(from.timeIntervalSince1970 * 1000),
            "to": Int(to.timeIntervalSince1970 * 1000),
        ])
        return ((result.data as? [String: Any])?["accepted"] as? NSNumber)?.intValue ?? 0
    }

    /// Register hatched Wanderkin (sent in batches of 50). Returns accepted ids and refused ids with reasons.
    static func registerKin(_ uploads: [[String: Any]]) async throws
        -> (accepted: [String], refused: [String: String], firsts: [String]) {
        var accepted: [String] = []
        var refused: [String: String] = [:]
        var firsts: [String] = []
        var start = 0
        while start < uploads.count {
            let batch = Array(uploads[start..<min(start + 50, uploads.count)])
            start += 50
            let result = try await callable("registerKin").call(["kin": batch])
            let data = result.data as? [String: Any] ?? [:]
            accepted += data["accepted"] as? [String] ?? []
            firsts += data["firsts"] as? [String] ?? []
            for r in data["refused"] as? [[String: Any]] ?? [] {
                if let id = r["id"] as? String { refused[id] = r["reason"] as? String ?? "refused" }
            }
        }
        return (accepted, refused, firsts)
    }

    /// Every First Discoverer so far, keyed "fox_normal".
    static func worldFirsts() async throws -> [String: WorldFirst] {
        let d = try await call("worldFirsts")
        var out: [String: WorldFirst] = [:]
        for (key, v) in d["firsts"] as? [String: Any] ?? [:] {
            guard let f = v as? [String: Any], let name = f["name"] as? String else { continue }
            let ms = (f["at"] as? NSNumber)?.doubleValue ?? 0
            out[key] = WorldFirst(name: name, at: Date(timeIntervalSince1970: ms / 1000))
        }
        return out
    }

    /// This month's Great Migration totals.
    static func migrationStatus() async throws -> MigrationStatus {
        let d = try await call("migrationStatus")
        return MigrationStatus(month: d["month"] as? String ?? "",
                               totalSteps: (d["totalSteps"] as? NSNumber)?.intValue ?? 0,
                               mySteps: (d["mySteps"] as? NSNumber)?.intValue ?? 0,
                               fetchedAt: Date())
    }

    // MARK: Friends

    /// Reserve (or fetch) this Wanderer's friend code, keeping the offline one if it's free.
    static func friendCode(preferred: String?) async throws -> (code: String, name: String) {
        let result = try await callable("myFriendCode").call(["preferred": preferred ?? ""])
        let d = result.data as? [String: Any] ?? [:]
        return (d["code"] as? String ?? "", d["name"] as? String ?? "")
    }

    static func addFriend(code: String) async throws -> Friend {
        let result = try await callable("addFriend").call(["code": code])
        let d = result.data as? [String: Any] ?? [:]
        return Friend(code: d["code"] as? String ?? code, name: d["name"] as? String ?? "A Wanderer",
                      addedAt: Date(), uid: d["uid"] as? String)
    }

    static func friends() async throws -> [Friend] {
        let result = try await callable("myFriends").call()
        let list = (result.data as? [String: Any])?["friends"] as? [[String: Any]] ?? []
        return list.compactMap { d in
            guard let uid = d["uid"] as? String else { return nil }
            let since = (d["since"] as? NSNumber)?.doubleValue ?? 0
            return Friend(code: d["code"] as? String ?? "", name: d["name"] as? String ?? "A Wanderer",
                          addedAt: Date(timeIntervalSince1970: since / 1000), uid: uid)
        }
    }

    static func removeFriend(uid: String) async throws {
        _ = try await callable("removeFriend").call(["uid": uid])
    }

    // MARK: Trades (the server runs the window and does the swap in one transaction)

    struct TradeInvite: Identifiable, Equatable {
        var id: String { tradeID }
        let tradeID: String
        let partnerUID: String
        let partnerName: String
        let startedByMe: Bool
        let status: String
    }

    /// A trade window as the server holds it, from this player's side.
    struct TradeSnapshot {
        let tradeID: String
        let me: String
        let partner: String
        let names: [String: String]
        let offers: [String: [String]]
        let revision: Int
        let confirmed: [String: Int]
        let status: String
        let messages: [TradeMessage]
        let kin: [String: Wanderkin]

        var partnerName: String { names[partner] ?? "A Wanderer" }
        func offer(_ uid: String) -> [Wanderkin] { (offers[uid] ?? []).compactMap { kin[$0] } }

        var session: TradeSession {
            TradeSession(id: UUID(), partnerName: partnerName, mine: offer(me), theirs: offer(partner),
                         revision: revision, confirmedMine: confirmed[me], confirmedTheirs: confirmed[partner],
                         messages: messages, cancelled: status == "cancelled")
        }
    }

    /// Tell the server about an Elder merge (keeper first, then the three that joined it).
    /// Returns false if the server refused it for good (it no longer matches what the server has).
    static func mergeElder(_ ids: [String]) async throws -> Bool {
        do {
            _ = try await call("mergeElder", ["keeper": ids[0], "others": Array(ids.dropFirst())])
            return true
        } catch let error as NSError where error.domain == FunctionsErrorDomain
                    && error.code == FunctionsErrorCode.failedPrecondition.rawValue {
            return false
        }
    }

    /// Every callable with a 20 s timeout (Firebase's default is 70 s, which leaves spinners and trade polling
    /// hanging on a dead connection).
    private static func callable(_ name: String) -> HTTPSCallable {
        let fn = Functions.functions().httpsCallable(name)
        fn.timeoutInterval = 20
        return fn
    }

    private static func call(_ name: String, _ data: [String: Any] = [:]) async throws -> [String: Any] {
        let result = try await callable(name).call(data)
        return result.data as? [String: Any] ?? [:]
    }

    static func openTrade(with partnerUID: String) async throws -> String {
        try await call("tradeOpen", ["partnerUid": partnerUID])["tradeId"] as? String ?? ""
    }

    static func trade(_ tradeID: String) async throws -> TradeSnapshot {
        let d = try await call("tradeView", ["tradeId": tradeID])
        let me = currentUID ?? ""
        let players = d["players"] as? [String] ?? []
        let partner = players.first { $0 != me } ?? ""
        var confirmed: [String: Int] = [:]
        for (k, v) in d["confirmed"] as? [String: Any] ?? [:] { if let n = v as? NSNumber { confirmed[k] = n.intValue } }
        let messages: [TradeMessage] = (d["messages"] as? [[String: Any]] ?? []).compactMap { m in
            guard let preset = (m["preset"] as? String).flatMap(TradeMessage.Preset.init(rawValue:)) else { return nil }
            let at = (m["at"] as? NSNumber)?.doubleValue ?? 0
            return TradeMessage(side: (m["uid"] as? String) == me ? .me : .them, preset: preset,
                                at: Date(timeIntervalSince1970: at / 1000))
        }
        var kin: [String: Wanderkin] = [:]
        for (id, v) in d["kin"] as? [String: Any] ?? [:] {
            if let dict = v as? [String: Any], let k = Wanderkin(server: dict) { kin[id] = k }
        }
        return TradeSnapshot(tradeID: tradeID, me: me, partner: partner, names: d["names"] as? [String: String] ?? [:],
                             offers: d["offers"] as? [String: [String]] ?? [:],
                             revision: (d["revision"] as? NSNumber)?.intValue ?? 0, confirmed: confirmed,
                             status: d["status"] as? String ?? "open", messages: messages, kin: kin)
    }

    static func setTradeOffer(_ tradeID: String, kinIDs: [String]) async throws {
        _ = try await call("tradeSetOffer", ["tradeId": tradeID, "kinIds": kinIDs])
    }

    static func sayInTrade(_ tradeID: String, _ preset: TradeMessage.Preset) async throws {
        _ = try await call("tradeSay", ["tradeId": tradeID, "preset": preset.rawValue])
    }

    static func confirmTrade(_ tradeID: String, revision: Int) async throws {
        _ = try await call("tradeConfirm", ["tradeId": tradeID, "revision": revision])
    }

    static func cancelTrade(_ tradeID: String) async throws {
        _ = try await call("tradeCancel", ["tradeId": tradeID])
    }

    static func openTrades() async throws -> [TradeInvite] {
        (try await call("myTrades")["trades"] as? [[String: Any]] ?? []).compactMap { t in
            guard let id = t["tradeId"] as? String else { return nil }
            return TradeInvite(tradeID: id, partnerUID: t["partnerUid"] as? String ?? "",
                               partnerName: t["partnerName"] as? String ?? "A Wanderer",
                               startedByMe: t["startedByMe"] as? Bool ?? false,
                               status: t["status"] as? String ?? "open")
        }
    }

    // MARK: Wanderer name

    /// Save a name made of two preset words. Returns the saved name.
    static func setName(adjective: String, noun: String) async throws -> String {
        try await call("setName", ["adjective": adjective, "noun": noun])["name"] as? String ?? "\(adjective) \(noun)"
    }
}
