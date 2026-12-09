import Foundation

/// Trading (design doc "Trading"): any Wanderer can trade with any other. Safeguards built in here:
/// - The trade window shows both sides in full (each offer is a full snapshot of the animals).
/// - Both players confirm, and any change to either side resets both confirmations (the trade "locks").
///   A confirmation names the exact revision it agreed to, so a late change can never slip through.
/// - No free-text chat: only preset messages.
/// - No real money anywhere in a trade.
/// - Each animal's history travels with it.
/// The server will run sessions between players; the same rules apply there.
public struct TradeSession: Codable, Equatable, Identifiable {
    public enum Side: String, Codable { case me, them }

    public var id: UUID
    public var partnerName: String
    public private(set) var mine: [Wanderkin] = []
    public private(set) var theirs: [Wanderkin] = []
    /// Goes up on every change to either offer.
    public private(set) var revision = 0
    /// The revision each side confirmed (nil = not confirmed).
    public private(set) var confirmedMine: Int?
    public private(set) var confirmedTheirs: Int?
    public private(set) var messages: [TradeMessage] = []
    public private(set) var cancelled = false

    public static let maxPerSide = 4

    public init(id: UUID = UUID(), partnerName: String) {
        self.id = id
        self.partnerName = partnerName
    }

    /// A trade window as the server sees it (online trades). The server enforces the same rules.
    public init(id: UUID, partnerName: String, mine: [Wanderkin], theirs: [Wanderkin], revision: Int,
                confirmedMine: Int?, confirmedTheirs: Int?, messages: [TradeMessage], cancelled: Bool) {
        self.id = id
        self.partnerName = partnerName
        self.mine = mine
        self.theirs = theirs
        self.revision = revision
        self.confirmedMine = confirmedMine
        self.confirmedTheirs = confirmedTheirs
        self.messages = messages
        self.cancelled = cancelled
    }

    public mutating func setOffer(_ kin: [Wanderkin], side: Side) {
        guard !cancelled, !isComplete else { return }
        let capped = Array(kin.prefix(Self.maxPerSide))
        switch side {
        case .me: guard capped != mine else { return }; mine = capped
        case .them: guard capped != theirs else { return }; theirs = capped
        }
        revision += 1
        confirmedMine = nil
        confirmedTheirs = nil
    }

    /// Confirm the trade exactly as it stands at `revision`. Ignored if anything changed since.
    @discardableResult
    public mutating func confirm(_ side: Side, revision r: Int) -> Bool {
        guard !cancelled, r == revision, !(mine.isEmpty && theirs.isEmpty) else { return false }
        switch side {
        case .me: confirmedMine = r
        case .them: confirmedTheirs = r
        }
        return true
    }

    public func hasConfirmed(_ side: Side) -> Bool {
        (side == .me ? confirmedMine : confirmedTheirs) == revision
    }

    public var isComplete: Bool { !cancelled && hasConfirmed(.me) && hasConfirmed(.them) }

    public mutating func say(_ m: TradeMessage.Preset, from side: Side, at date: Date) {
        messages.append(TradeMessage(side: side, preset: m, at: date))
    }

    public mutating func cancel() { cancelled = true }
}

/// Preset messages only (no free text with strangers).
public struct TradeMessage: Codable, Equatable {
    public enum Preset: String, Codable, CaseIterable {
        case hello, love, thinking, deal, noThanks, wow, thanks

        public var text: String {
            switch self {
            case .hello: return "👋 Hi!"
            case .love: return "😍 Love it!"
            case .thinking: return "🤔 Hmm…"
            case .deal: return "🤝 Deal?"
            case .noThanks: return "🙅 No thanks"
            case .wow: return "🤩 Wow!"
            case .thanks: return "💛 Thank you!"
            }
        }
    }
    public var side: TradeSession.Side
    public var preset: Preset
    public var at: Date
}

/// One line of an animal's history: it travels with the animal through every trade.
public struct KinHistoryEntry: Codable, Equatable {
    public enum Kind: String, Codable { case hatched, traded }
    public var kind: Kind
    public var date: Date
    /// Who it went to (trades) or who hatched it.
    public var wanderer: String
}

extension GameEngine {
    public enum TradeError: Error, Equatable {
        case notConfirmed, notOwned, isBuddy, busy, firstKin, nothingToTrade
    }

    /// Animals you can't offer: your walking buddy, animals on a trip or with a pairing egg, and your First Kin.
    /// (First Kin staying put is an assumption; its badge is permanent.)
    public func untradeable(_ state: GameState) -> Set<UUID> {
        var s = busyParents(state).union(awayKin(state))
        if let b = state.buddyID { s.insert(b) }
        state.kin.filter(\.isFirstKin).forEach { s.insert($0.id) }
        return s
    }

    /// Carry out a trade both sides confirmed: your offer leaves, theirs arrives with its history plus this trade.
    public func completeTrade(_ session: TradeSession, me: String, state: inout GameState, now: Date) -> Result<[Wanderkin], TradeError> {
        guard session.isComplete else { return .failure(.notConfirmed) }
        guard !(session.mine.isEmpty && session.theirs.isEmpty) else { return .failure(.nothingToTrade) }
        let owned = Set(state.kin.map(\.id))
        guard session.mine.allSatisfy({ owned.contains($0.id) }) else { return .failure(.notOwned) }
        let blocked = untradeable(state)
        for k in session.mine where blocked.contains(k.id) {
            if state.buddyID == k.id { return .failure(.isBuddy) }
            if k.isFirstKin { return .failure(.firstKin) }
            return .failure(.busy)
        }
        let leaving = Set(session.mine.map(\.id))
        state.kin.removeAll { leaving.contains($0.id) }
        var arrived: [Wanderkin] = []
        for var k in session.theirs {
            k.history = (k.history ?? []) + [KinHistoryEntry(kind: .traded, date: now, wanderer: me)]
            k.isFirstKin = false
            k.tradeCount = (k.tradeCount ?? 0) + 1
            arrived.append(k)
        }
        state.kin += arrived
        arrived.forEach { state.markDiscovered($0.species) }
        state.trades = (state.trades ?? 0) + 1
        return .success(arrived)
    }
}
