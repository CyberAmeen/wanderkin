import Foundation

// Living den, phase 2 (design doc: "Your den > Living den"): treats and toys bought with walked steps,
// feeding, friendships between residents, mood, and the den's daily rhythm. No-guilt care (Amin, Dec 13):
// nothing here drops or goes wrong while the player is away.

extension DenTreat {
    public var title: String { self == .starfruit ? "Starfruit" : rawValue.capitalized }
    /// Den shop price in walked steps (PLACEHOLDER). Starfruit can't be bought: it's only found on long trips.
    public var price: Int? {
        switch self {
        case .berries, .seeds: 50
        case .acorns, .mushrooms: 80
        case .fish: 120
        case .honey: 150
        case .starfruit: nil
        }
    }
}

extension DenToy {
    public var title: String {
        switch self {
        case .ball: "Ball"
        case .yarn: "Yarn ball"
        case .featherWand: "Feather wand"
        case .stick: "Stick"
        case .bubbles: "Bubble wand"
        case .top: "Spinning top"
        }
    }
    /// One-time buy in walked steps (PLACEHOLDER).
    public var price: Int {
        switch self {
        case .stick: 300
        case .ball: 800
        case .yarn: 900
        case .top: 1_200
        case .bubbles: 1_500
        case .featherWand: 1_800
        }
    }
}

/// How an animal feels right now. It only steers what it does in the den; nothing bad comes of ignoring it.
public enum DenMood: String, Codable, CaseIterable {
    case happy, sleepy, peckish, bored, excited, wishing

    public var title: String { rawValue.capitalized }
}

/// The den's day, following the real clock (finer than TimeOfDay's four skies).
public enum DenPhase: String, CaseIterable {
    case dawn, morning, midday, afternoon, sunset, night

    public static func at(_ date: Date, calendar: Calendar = .current) -> DenPhase {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
        switch h {
        case 5..<7.5: return .dawn
        case 7.5..<11: return .morning
        case 11..<14: return .midday
        case 14..<17.5: return .afternoon
        case 17.5..<20: return .sunset
        default: return .night
        }
    }
}

/// Meals at the food bowl: everyone gathers to eat at real breakfast, lunch and dinner times.
public enum DenMeal: String, Codable, CaseIterable {
    case breakfast, lunch, dinner

    /// Local hours (start inclusive, end exclusive).
    public var hours: Range<Double> {
        switch self {
        case .breakfast: 7..<9
        case .lunch: 12..<13.5
        case .dinner: 18..<19.5
        }
    }

    public static func at(_ date: Date, calendar: Calendar = .current) -> DenMeal? {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        return allCases.first { $0.hours.contains(h) }
    }
}

/// What the player has for the den: treats in the pantry basket and toys in the toy box.
public struct DenSupplies: Codable, Equatable {
    public var treats: [DenTreat: Int] = [:]
    public var toys: [DenToy] = []
    public init() {}
    public func count(_ t: DenTreat) -> Int { treats[t] ?? 0 }
}

/// Friendship between two residents: grows as they spend time together. Order of the pair doesn't matter.
public struct KinPair: Codable, Hashable {
    public let a: UUID, b: UUID
    public init(_ x: UUID, _ y: UUID) {
        if x.uuidString < y.uuidString { a = x; b = y } else { a = y; b = x }
    }
    public func other(than id: UUID) -> UUID? { id == a ? b : id == b ? a : nil }
}

public enum Friendship {
    /// Points to count as best friends (PLACEHOLDER: ~2 weeks of daily den time).
    public static let bestFriendAt = 60
    public static let capPerPairPerDay = 6
}

extension GameEngine {
    public enum DenShopError: Error, Equatable { case notForSale, alreadyOwned, notEnoughSteps(missing: Int), noneLeft }

    /// Buy treats for the pantry with walked steps.
    public func buyTreat(_ t: DenTreat, count: Int = 1, state: inout GameState) -> Result<Int, DenShopError> {
        guard let price = t.price else { return .failure(.notForSale) }
        let cost = price * max(1, count)
        let wallet = state.wallet ?? 0
        guard wallet >= cost else { return .failure(.notEnoughSteps(missing: cost - wallet)) }
        state.wallet = wallet - cost
        var s = state.supplies ?? DenSupplies()
        s.treats[t, default: 0] += max(1, count)
        state.supplies = s
        return .success(s.count(t))
    }

    public func buyToy(_ toy: DenToy, state: inout GameState) -> Result<DenToy, DenShopError> {
        var s = state.supplies ?? DenSupplies()
        guard !s.toys.contains(toy) else { return .failure(.alreadyOwned) }
        let wallet = state.wallet ?? 0
        guard wallet >= toy.price else { return .failure(.notEnoughSteps(missing: toy.price - wallet)) }
        state.wallet = wallet - toy.price
        s.toys.append(toy)
        state.supplies = s
        return .success(toy)
    }

    /// Feed one treat from the pantry. Returns the bond added (the favourite treat is discovered on the way).
    public func feed(_ kinID: UUID, _ t: DenTreat, state: inout GameState, now: Date,
                     calendar: Calendar = .current) -> Result<Int, DenShopError> {
        var s = state.supplies ?? DenSupplies()
        guard s.count(t) > 0 else { return .failure(.noneLeft) }
        guard state.kin.contains(where: { $0.id == kinID }) else { return .failure(.noneLeft) }
        s.treats[t] = s.count(t) - 1
        if s.treats[t] == 0 { s.treats[t] = nil }
        state.supplies = s
        var rng = SystemRandomNumberGenerator()
        var day = denDay(state: &state, now: now, calendar: calendar, rng: &rng)
        day.fed = (day.fed ?? []).union([kinID])
        state.denDay = day
        return .success(touch(kinID, .treat(t), state: &state, now: now, calendar: calendar))
    }

    /// Trips bring back a treat or two (longer trips, more; a long trip may find a starfruit).
    func tripTreats<R: RandomNumberGenerator>(_ length: TripLength, rng: inout R) -> [DenTreat] {
        let buyable = DenTreat.allCases.filter { $0.price != nil }
        let n = switch length { case .short: 1; case .medium: 2; case .long: 3 }
        var out = (0..<n).map { _ in buyable.randomElement(using: &rng)! }
        if length == .long, Double.random(in: 0..<1, using: &rng) < 0.25 { out.append(.starfruit) }
        return out
    }

    // MARK: Friendship

    /// Two residents spent time together (greeted, played, napped side by side). Capped per pair per day.
    @discardableResult
    public func addFriendship(_ x: UUID, _ y: UUID, points: Int = 1, state: inout GameState, now: Date,
                              calendar: Calendar = .current) -> Int {
        guard x != y, state.kin.contains(where: { $0.id == x }), state.kin.contains(where: { $0.id == y }) else { return 0 }
        let pair = KinPair(x, y)
        var rng = SystemRandomNumberGenerator()
        var day = denDay(state: &state, now: now, calendar: calendar, rng: &rng)
        let used = day.friendship?[pair] ?? 0
        let added = max(0, min(points, Friendship.capPerPairPerDay - used))
        guard added > 0 else { return 0 }
        day.friendship = (day.friendship ?? [:]).merging([pair: used + added]) { _, new in new }
        state.denDay = day
        state.friendships = (state.friendships ?? [:]).merging([pair: (state.friendships?[pair] ?? 0) + added]) { _, new in new }
        return added
    }

    /// The resident this one is closest to, if they've become best friends.
    public func bestFriend(of id: UUID, state: GameState) -> UUID? {
        let owned = Set(state.kin.map(\.id))
        var best: (id: UUID, points: Int)?
        for (pair, points) in state.friendships ?? [:] where points >= Friendship.bestFriendAt {
            guard let other = pair.other(than: id), owned.contains(other) else { continue }
            if points > (best?.points ?? 0) { best = (other, points) }
        }
        return best?.id
    }

    public func friendship(_ x: UUID, _ y: UUID, state: GameState) -> Int { state.friendships?[KinPair(x, y)] ?? 0 }

    // MARK: Mood

    /// How an animal feels right now (steers its den behaviour only).
    public func mood(_ kinID: UUID, state: GameState, now: Date, calendar: Calendar = .current) -> DenMood {
        guard let kin = state.kin.first(where: { $0.id == kinID }) else { return .happy }
        let today = state.denDay?.day == DayKey.of(now, calendar: calendar) ? state.denDay : nil
        if today?.wishes.contains(where: { $0.kinID == kinID && !$0.granted }) == true { return .wishing }
        let phase = DenPhase.at(now, calendar: calendar)
        let t = kin.personality?.temperament
        if phase == .night || (t == .sleepy && (phase == .midday || phase == .dawn)) { return .sleepy }
        let fed = today?.fed?.contains(kinID) == true
        if !fed, DenMeal.at(now, calendar: calendar) != nil || t == .hungry { return .peckish }
        if (today?.touched[kinID] ?? 0) >= 6 { return .happy }
        switch t {
        case .playful?, .showoff?: return phase == .morning || phase == .afternoon ? .excited : .bored
        case .curious?: return .bored
        default: return .happy
        }
    }
}
