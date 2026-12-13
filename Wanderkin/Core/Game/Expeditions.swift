import Foundation

/// How far a trip goes. Every step you walk moves every trip forward by one step,
/// so "far" literally means "as far as you walk". Longer trips bring rarer finds.
public enum TripLength: String, Codable, CaseIterable, Identifiable {
    case short, medium, long
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .short: return "Stroll"
        case .medium: return "Trek"
        case .long: return "Journey"
        }
    }
}

/// One Wanderkin out exploring.
public struct Expedition: Codable, Equatable, Identifiable {
    public var id: UUID
    public var kinID: UUID
    public var length: TripLength
    public var stepsRequired: Int
    public var steps: Int
    public var startedAt: Date
    /// Steps actually walked on this trip (the rest of `steps` came from walking-party bonus).
    public var walkedSteps: Int?
    /// A Kinlands landmark this trip visits (it brings home a postcard from there).
    public var destination: Int?

    /// Walking with a party makes finds likelier: up to double, matching how much of the trip was boosted.
    public var findBoost: Double {
        guard let walked = walkedSteps, walked > 0 else { return 1 }
        return min(2, max(1, Double(steps) / Double(walked)))
    }

    public var progress: Double { stepsRequired > 0 ? min(1, Double(steps) / Double(stepsRequired)) : 1 }
    public var isBack: Bool { steps >= stepsRequired }
    public var stepsLeft: Int { max(0, stepsRequired - steps) }
}

/// What a returning Wanderkin brings home.
public struct ExpeditionFind: Equatable {
    public var bonusSteps: Int
    /// A decor item found on the way (placed straight into the den), if any.
    public var decor: PlacedDecor?
    /// Treats found on the way (added to the den pantry).
    public var treats: [DenTreat] = []
}

/// PLACEHOLDER numbers, to tune by feel. Rewards = bonus spendable steps + a chance of decor,
/// with longer trips finding pricier decor. (Rewards decided by Amin, Dec 8 2026; numbers still placeholders.)
public struct ExpeditionBalance: Codable, Equatable {
    public var maxTrips = 3
    public func steps(_ l: TripLength) -> Int { [.short: 2_000, .medium: 6_000, .long: 15_000][l]! }
    public func bonus(_ l: TripLength) -> Int { [.short: 300, .medium: 1_200, .long: 4_000][l]! }
    public func decorChance(_ l: TripLength) -> Double { [.short: 0.15, .medium: 0.4, .long: 0.8][l]! }
    /// Decor up to this price can be found on a trip of this length.
    public func maxDecorPrice(_ l: TripLength) -> Int { [.short: 1_000, .medium: 3_000, .long: .max][l]! }
    public init() {}
}

extension GameEngine {
    public enum ExpeditionError: Error, Equatable { case notOwned, isBuddy, alreadyAway, tooManyTrips }

    /// Wanderkin out on a trip right now (they're not in the den and can't pair or be the buddy).
    public func awayKin(_ state: GameState) -> Set<UUID> { Set((state.expeditions ?? []).map(\.kinID)) }

    /// Send a Wanderkin out. Your walking buddy stays with you, so it can't go.
    public func sendOnExpedition(_ kinID: UUID, length: TripLength, rules: ExpeditionBalance = .init(),
                                 state: inout GameState, now: Date) -> Result<Expedition, ExpeditionError> {
        guard state.kin.contains(where: { $0.id == kinID }) else { return .failure(.notOwned) }
        guard state.buddyID != kinID else { return .failure(.isBuddy) }
        guard !awayKin(state).contains(kinID) else { return .failure(.alreadyAway) }
        guard (state.expeditions ?? []).count < rules.maxTrips else { return .failure(.tooManyTrips) }
        let trip = Expedition(id: UUID(), kinID: kinID, length: length, stepsRequired: rules.steps(length),
                              steps: 0, startedAt: now, walkedSteps: 0)
        state.expeditions = (state.expeditions ?? []) + [trip]
        return .success(trip)
    }

    /// Move every trip forward. Returns the trips that just got back.
    func advanceExpeditions(_ n: Int, bonus: Int = 0, state: inout GameState) -> [GameEvent] {
        guard var trips = state.expeditions, n > 0 else { return [] }
        var events: [GameEvent] = []
        for i in trips.indices where !trips[i].isBack {
            let before = trips[i].steps
            trips[i].steps = min(trips[i].stepsRequired, trips[i].steps + n + bonus)
            // Count the walked share of the progress (walked first, bonus on top).
            trips[i].walkedSteps = (trips[i].walkedSteps ?? before) + min(n, trips[i].steps - before)
            if trips[i].isBack { events.append(.expeditionReturned(tripID: trips[i].id)) }
        }
        state.expeditions = trips
        return events
    }

    /// Open a returned trip: bonus steps go to the wallet, found decor goes into the den.
    public func collectExpedition<R: RandomNumberGenerator>(_ tripID: UUID, decor: DecorCatalog,
                                                            rules: ExpeditionBalance = .init(),
                                                            state: inout GameState, rng: inout R) -> ExpeditionFind? {
        guard let i = state.expeditions?.firstIndex(where: { $0.id == tripID }),
              let trip = state.expeditions?[i], trip.isBack else { return nil }
        state.expeditions?.remove(at: i)
        noteTrip(trip, state: &state)
        notePostcard(trip, state: &state)
        let bonus = rules.bonus(trip.length)
        state.wallet = (state.wallet ?? 0) + bonus
        var found: PlacedDecor?
        let pool = decor.items.filter { $0.price <= rules.maxDecorPrice(trip.length) }
        if !pool.isEmpty, Double.random(in: 0..<1, using: &rng) < min(1, rules.decorChance(trip.length) * trip.findBoost) {
            // Pricier items are luckier finds: weight each item by its price.
            let total = pool.reduce(0) { $0 + $1.price }
            var pick = Int.random(in: 0..<max(1, total), using: &rng)
            let item = pool.first { pick -= $0.price; return pick < 0 } ?? pool[0]
            let placed = PlacedDecor(id: UUID(), item: item.id, x: Double.random(in: 0.1...0.9, using: &rng),
                                     depth: Double.random(in: 0...1, using: &rng))
            state.decor = (state.decor ?? []) + [placed]
            found = placed
        }
        let treats = tripTreats(trip.length, rng: &rng)
        var supplies = state.supplies ?? DenSupplies()
        for t in treats { supplies.treats[t, default: 0] += 1 }
        state.supplies = supplies
        return ExpeditionFind(bonusSteps: bonus, decor: found, treats: treats)
    }
}
