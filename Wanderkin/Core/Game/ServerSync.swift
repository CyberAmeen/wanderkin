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
    /// Your Wanderer name as the server knows it ("Mossy Fern", or "Wanderer WK7Q" until you pick one).
    public var name: String?
    /// Online trades already carried out on this phone.
    public var appliedTrades: [String]?
    /// Elder merges made on this phone that the server hasn't heard about yet (keeper id first).
    public var pendingMerges: [[String]]?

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

    /// Remember an Elder merge for the server. Only needed when all four are registered there;
    /// otherwise the keeper simply registers later as an Elder and the other three never existed online.
    public mutating func queueElderMerge(keeper: UUID, others: [UUID]) {
        let ids = ([keeper] + others).map(\.uuidString)
        guard ids.allSatisfy({ registered[$0] != nil }) else { return }
        pendingMerges = (pendingMerges ?? []) + [ids]
    }

    /// The server took (or refused for good) a merge: forget it, and the three that joined the Elder.
    public mutating func finishMerge(_ ids: [String]) {
        pendingMerges?.removeAll { $0 == ids }
        if pendingMerges?.isEmpty == true { pendingMerges = nil }
        for id in ids.dropFirst() { registered[id] = nil }
    }

    /// Steps walked since the last sync (never negative).
    public func pendingSteps(totalSteps: Int) -> Int { max(0, totalSteps - syncedSteps) }

    /// Record a server answer.
    public mutating func apply(accepted: [String], refused newRefused: [String: String], kin: [Wanderkin]) {
        let byID = Dictionary(uniqueKeysWithValues: kin.map { ($0.id.uuidString, $0) })
        for id in accepted { registered[id] = byID[id]?.name ?? "" }
        // Over today's limit isn't final: those are sent again on a later day.
        let final = newRefused.filter { $0.value != "refuse-daily" }
        if !final.isEmpty { refused = (refused ?? [:]).merging(final) { _, new in new } }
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

extension Wanderkin {
    /// An animal as the server sends it (trade windows, arrivals). nil if the data is unusable.
    public init?(server d: [String: Any]) {
        guard let idString = d["id"] as? String, let id = UUID(uuidString: idString),
              let species = d["species"] as? String else { return nil }
        let ms = (d["hatchedAt"] as? NSNumber)?.doubleValue ?? 0
        self.init(id: id, species: species, name: d["name"] as? String,
                  hatchedAt: Date(timeIntervalSince1970: ms / 1000), isFirstKin: false, stepsTogether: 0,
                  fromEgg: (d["fromEgg"] as? String) == "starter" ? .starter(pattern: 0) : .gift)
        parentSpecies = d["parentSpecies"] as? [String]
        morph = (d["morph"] as? String).flatMap(Morph.init(rawValue:))
        carried = (d["carried"] as? String).flatMap(Carried.init(rawValue:))
        starSeed = (d["starSeed"] as? String).flatMap(UInt64.init)
        constellation = d["constellation"] as? String
        coat = d["coat"] as? String
        isElder = (d["isElder"] as? Bool) == true ? true : nil
        tradeCount = (d["tradeCount"] as? NSNumber)?.intValue
        if let h = d["history"] as? [[String: Any]] {
            history = h.compactMap { e in
                guard let kind = (e["kind"] as? String).flatMap(KinHistoryEntry.Kind.init(rawValue:)) else { return nil }
                let at = (e["date"] as? NSNumber)?.doubleValue ?? 0
                return KinHistoryEntry(kind: kind, date: Date(timeIntervalSince1970: at / 1000),
                                       wanderer: e["wanderer"] as? String ?? "A Wanderer")
            }
        }
    }
}
