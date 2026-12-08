import Foundation

public enum GrowthStage: String, Codable, CaseIterable, Comparable {
    case baby, young, grown, elder

    public static func < (a: GrowthStage, b: GrowthStage) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    public var title: String { rawValue.capitalized }
}

public struct Egg: Codable, Equatable, Identifiable {
    public enum Kind: Codable, Equatable {
        /// One of the three plain mystery eggs in the starter nest (pattern 0, 1 or 2).
        case starter(pattern: Int)
        /// The day-two gift egg.
        case gift
    }

    public var id: UUID
    public var kind: Kind
    public var stepsRequired: Int
    public var steps: Int
    public var receivedAt: Date

    public init(id: UUID = UUID(), kind: Kind, stepsRequired: Int, steps: Int = 0, receivedAt: Date) {
        self.id = id
        self.kind = kind
        self.stepsRequired = stepsRequired
        self.steps = steps
        self.receivedAt = receivedAt
    }

    public var progress: Double { stepsRequired > 0 ? min(1, Double(steps) / Double(stepsRequired)) : 1 }
    public var isReady: Bool { steps >= stepsRequired }
    public var stepsLeft: Int { max(0, stepsRequired - steps) }
}

/// One animal the player owns. (Locally stored for now; the server becomes the owner later.)
public struct Wanderkin: Codable, Equatable, Identifiable {
    public var id: UUID
    /// Matches the folder name under Creatures/ ("fox", "owlcat", ...).
    public var species: String
    /// Player-given name; nil until named.
    public var name: String?
    public var hatchedAt: Date
    /// The player's very first Wanderkin keeps this badge forever.
    public var isFirstKin: Bool
    /// Steps walked while this one was the walking buddy.
    public var stepsTogether: Int
    public var fromEgg: Egg.Kind

    public init(id: UUID = UUID(), species: String, name: String? = nil, hatchedAt: Date,
                isFirstKin: Bool, stepsTogether: Int = 0, fromEgg: Egg.Kind) {
        self.id = id
        self.species = species
        self.name = name
        self.hatchedAt = hatchedAt
        self.isFirstKin = isFirstKin
        self.stepsTogether = stepsTogether
        self.fromEgg = fromEgg
    }

    public func stage(_ balance: GameBalance) -> GrowthStage {
        if stepsTogether >= balance.grownAtSteps { return .grown }
        if stepsTogether >= balance.youngAtSteps { return .young }
        return .baby
    }
}

/// Everything about one player's game that gets saved.
public struct GameState: Codable, Equatable {
    public var version = 1
    public var createdAt: Date
    /// Eggs not yet hatched. All of them incubate at once.
    public var eggs: [Egg] = []
    public var kin: [Wanderkin] = []
    public var buddyID: UUID?
    /// Steps up to this moment have been counted. nil until the player picks their first egg.
    public var stepsCountedThrough: Date?
    public var totalSteps: Int = 0
    public var hasPickedStarter = false
    public var giftEggGranted = false

    public init(createdAt: Date) { self.createdAt = createdAt }

    public var buddy: Wanderkin? { kin.first { $0.id == buddyID } }
}

/// Things that happened during an update, for the UI to celebrate.
public enum GameEvent: Equatable {
    case eggHatched(eggID: UUID, kinID: UUID)
    case grewUp(kinID: UUID, stage: GrowthStage)
    case giftEggArrived(eggID: UUID)
}
