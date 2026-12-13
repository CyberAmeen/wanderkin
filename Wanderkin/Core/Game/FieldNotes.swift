import Foundation

/// Field Notes: every species in the Book has four notes to fill in, so owning one is the start of the
/// story, not the end. Fill all four and the species is Studied: a gold star on its Book page and a
/// one-off step reward. Four notes × 332 species turns the collection into 1,328 small goals, and
/// rewards walking with (and sending out) every kind of animal instead of one favourite.
///
/// Never touches rarity, morph odds or hatching. PLACEHOLDER numbers (Dec 13 2026), tune by feel.
public enum FieldNote: String, Codable, CaseIterable, Identifiable {
    /// Own one (hatched or traded for).
    case spotted
    /// Walk this many steps with the species as your buddy (all of them together count).
    case strides
    /// Raise one to Grown.
    case raised
    /// Bring one home from a Journey (the longest trip).
    case farAfield

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .spotted: return "Spotted"
        case .strides: return "Strides"
        case .raised: return "Raised"
        case .farAfield: return "Far afield"
        }
    }

    public func detail(_ rarity: Rarity, rules: FieldNotesBalance) -> String {
        switch self {
        case .spotted: return "Have one in your den."
        case .strides: return "Walk \(rules.strides(rarity).formatted()) steps with one as your buddy."
        case .raised: return "Raise one to Grown."
        case .farAfield: return "Bring one home from a Journey."
        }
    }
}

public struct FieldNotesBalance: Codable, Equatable {
    public func strides(_ r: Rarity) -> Int {
        switch r {
        case .common: return 3_000
        case .uncommon: return 5_000
        case .rare: return 8_000
        case .superRare: return 12_000
        case .mythic: return 20_000
        }
    }

    /// Wallet steps for studying a species.
    public func reward(_ r: Rarity) -> Int {
        switch r {
        case .common: return 250
        case .uncommon: return 500
        case .rare: return 1_000
        case .superRare: return 2_000
        case .mythic: return 4_000
        }
    }
    public init() {}
}

/// What the save remembers (spotted and strides are read from the rest of the save).
public struct FieldNotesRecord: Codable, Equatable {
    /// Species you've raised one of to Grown.
    public var raised: [String] = []
    /// Species you've brought home from a Journey.
    public var farAfield: [String] = []
    /// Species whose study reward you've claimed.
    public var studied: [String] = []
    public init() {}
}

public struct FieldNotesProgress: Equatable {
    public var species: String
    public var rarity: Rarity
    public var done: Set<FieldNote>
    /// Buddy steps walked with this species so far (for the Strides bar).
    public var strideSteps: Int
    public var strideGoal: Int
    public var claimed: Bool

    public var isComplete: Bool { done.count == FieldNote.allCases.count }
    public var canClaim: Bool { isComplete && !claimed }
}

extension GameEngine {
    public func fieldNotes(_ species: String, rarity: Rarity, state: GameState,
                           rules: FieldNotesBalance = .init()) -> FieldNotesProgress {
        let rec = state.fieldNotes ?? FieldNotesRecord()
        var done = Set<FieldNote>()
        if state.discoveredSpecies.contains(species) { done.insert(.spotted) }
        let walked = state.stepsWithSpecies?[species] ?? 0
        let goal = rules.strides(rarity)
        if walked >= goal { done.insert(.strides) }
        // Raised: remembered when it happened, or visible right now (older saves).
        if rec.raised.contains(species) || state.kin.contains(where: { $0.species == species && $0.stage(balance) >= .grown }) {
            done.insert(.raised)
        }
        if rec.farAfield.contains(species) { done.insert(.farAfield) }
        return FieldNotesProgress(species: species, rarity: rarity, done: done, strideSteps: min(walked, goal),
                                  strideGoal: goal, claimed: rec.studied.contains(species))
    }

    /// Claim the study reward for a species with all four notes. Returns the wallet steps added.
    @discardableResult
    public func claimFieldNotes(_ species: String, rarity: Rarity, state: inout GameState,
                                rules: FieldNotesBalance = .init()) -> Int? {
        guard fieldNotes(species, rarity: rarity, state: state, rules: rules).canClaim else { return nil }
        var rec = state.fieldNotes ?? FieldNotesRecord()
        rec.studied.append(species)
        state.fieldNotes = rec
        let reward = rules.reward(rarity)
        state.wallet = (state.wallet ?? 0) + reward
        return reward
    }

    /// Species studied so far.
    public func studiedCount(_ state: GameState) -> Int { state.fieldNotes?.studied.count ?? 0 }

    /// Remember growth to Grown (called from `addSteps` with its events).
    func noteGrowth(_ events: [GameEvent], state: inout GameState) {
        for case let .grewUp(kinID, stage) in events where stage >= .grown {
            guard let species = state.kin.first(where: { $0.id == kinID })?.species else { continue }
            var rec = state.fieldNotes ?? FieldNotesRecord()
            if !rec.raised.contains(species) { rec.raised.append(species) }
            state.fieldNotes = rec
        }
    }

    /// Remember a Journey home (called when a trip is collected).
    func noteTrip(_ trip: Expedition, state: inout GameState) {
        guard trip.length == .long, let species = state.kin.first(where: { $0.id == trip.kinID })?.species else { return }
        var rec = state.fieldNotes ?? FieldNotesRecord()
        if !rec.farAfield.contains(species) { rec.farAfield.append(species) }
        state.fieldNotes = rec
    }
}
