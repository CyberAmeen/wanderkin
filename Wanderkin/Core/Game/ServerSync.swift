import Foundation

/// What the phone has already told the server (Sign in with Apple, Dec 9 2026).
/// The server owns every Wanderkin: each animal is registered there under its id, so it can't be copied
/// or claimed twice. Until the server rolls hatches itself, the phone hatches and then registers.
public struct ServerSync: Codable, Equatable {
    /// Firebase user id of the signed-in Wanderer.
    public var uid: String
    /// Total steps already sent to the server, and when.
    public var syncedSteps: Int = 0
    public var syncedAt: Date?
    /// Animals the server has accepted, with the name it knows ("" = unnamed).
    public var registered: [String: String] = [:]
    /// Animals the server refused, with why (shown on the account card; never retried automatically).
    public var refused: [String: String]?
    /// True once the server has reserved this player's friend code.
    public var friendCodeConfirmed: Bool?

    public init(uid: String) { self.uid = uid }

    /// Animals to send: new ones, plus ones renamed since they were registered. Refused ones are skipped.
    public func pendingKin(_ kin: [Wanderkin]) -> [Wanderkin] {
        kin.filter { k in
            let key = k.id.uuidString
            if refused?[key] != nil { return false }
            guard let known = registered[key] else { return true }
            return known != (k.name ?? "")
        }
    }

    /// Steps walked since the last sync (never negative).
    public func pendingSteps(totalSteps: Int) -> Int { max(0, totalSteps - syncedSteps) }

    /// Record a server answer.
    public mutating func apply(accepted: [String], refused newRefused: [String: String], kin: [Wanderkin]) {
        let byID = Dictionary(uniqueKeysWithValues: kin.map { ($0.id.uuidString, $0) })
        for id in accepted { registered[id] = byID[id]?.name ?? "" }
        if !newRefused.isEmpty { refused = (refused ?? [:]).merging(newRefused) { _, new in new } }
    }
}

extension Wanderkin {
    /// The fields the server stores for a registered animal (matches KinUpload in backend/functions/src/logic.ts).
    public var serverUpload: [String: Any] {
        var d: [String: Any] = [
            "id": id.uuidString,
            "species": species,
            "hatchedAt": Int(hatchedAt.timeIntervalSince1970 * 1000),
            "isFirstKin": isFirstKin,
            "isElder": isElder ?? false,
        ]
        switch fromEgg {
        case .starter: d["fromEgg"] = "starter"
        case .gift: d["fromEgg"] = "gift"
        case .pairing: d["fromEgg"] = "pairing"
        }
        if let name { d["name"] = name }
        if let parentSpecies { d["parentSpecies"] = parentSpecies }
        if let morph { d["morph"] = morph.rawValue }
        if let carried { d["carried"] = carried.rawValue }
        if let starSeed { d["starSeed"] = String(starSeed) }
        if let constellation { d["constellation"] = constellation }
        if let coat { d["coat"] = coat }
        return d
    }
}
