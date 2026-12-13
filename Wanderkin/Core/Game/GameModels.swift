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
        /// Made by pairing two Wanderkin. Which of the two results hatches depends on
        /// which parent you walk with more (that parent's shape becomes the body).
        /// For a mythic recipe both results are the same mythic.
        case pairing(parentA: UUID, parentB: UUID, ifALeads: String, ifBLeads: String)

        public var isPairing: Bool { if case .pairing = self { return true } else { return false } }
    }

    public var id: UUID
    public var kind: Kind
    public var stepsRequired: Int
    public var steps: Int
    public var receivedAt: Date
    /// Pairing eggs: steps walked with each parent as your buddy.
    public var stepsWithParent: [UUID: Int]?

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

    public var parents: (UUID, UUID)? {
        if case let .pairing(a, b, _, _) = kind { return (a, b) }
        return nil
    }

    /// Which result this egg would hatch right now (ties go to parent A until steps break them).
    public var leadingResult: String? {
        guard case let .pairing(a, b, ifA, ifB) = kind else { return nil }
        let sa = stepsWithParent?[a] ?? 0, sb = stepsWithParent?[b] ?? 0
        return sb > sa ? ifB : ifA
    }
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
    /// The two Wanderkin it was paired from (nil for nest and gift eggs).
    public var parentIDs: [UUID]?
    /// Their species, kept so the card can show parents even after a trade.
    public var parentSpecies: [String]?
    /// Rare color morph, if any.
    public var morph: Morph?
    /// A normal-looking hybrid can secretly carry Shadow or Cloud.
    public var carried: Carried?
    /// Starlit only: fixes this animal's unique star pattern forever.
    public var starSeed: UInt64?
    /// Starlit only: the real constellation its stars form, if they do.
    public var constellation: String?
    /// Real-world coat colour (base animals with coat art). Hidden while a morph shows.
    public var coat: String?
    /// Where it's been: hatched by, then each trade (travels with the animal).
    public var history: [KinHistoryEntry]?
    /// How many times it has changed hands.
    public var tradeCount: Int?
    /// Made by merging four Grown of its species.
    public var isElder: Bool?
    /// Temperament, quirk and hidden likes (rolled at hatch; old saves get one in repair).
    public var personality: Personality?
    /// Bond from touch, play and wishes (walking together adds on top; see `bond`).
    public var bondPoints: Int?
    /// stepsTogether when the current bond started (lets a bond restart without losing growth).
    public var bondStepBase: Int?
    /// Where the player last left it in the den.
    public var restSpot: DenSpot?
    /// Kinlands distance, regions and Ancients this Wanderkin travelled with you (travels with it in trades).
    public var travels: KinTravels?

    public var morphTrait: MorphTrait { MorphTrait(morph: morph, carried: carried) }

    /// "Starlit Owlcat · Orion", "Shadow Fox", "Fox"
    public func title(speciesName: String) -> String {
        var t = morph.map { "\($0 == .starlit ? "Starlit" : $0.title) \(speciesName)" } ?? speciesName
        if let constellation { t += " · \(constellation)" }
        return t
    }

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
        if isElder == true { return .elder }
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
    /// Steps walked with each species as your buddy (raises that species' morph odds).
    public var stepsWithSpecies: [String: Int]?
    /// Steps available to spend in the den shop (every walked step lands here once).
    public var wallet: Int?
    /// Decor standing in the den.
    public var decor: [PlacedDecor]?
    /// Walking-party bonus already used today (resets each day).
    public var partyBonusDay: Date?
    public var partyStepsToday: Int?
    /// Your friend code and friends.
    public var friendCode: String?
    public var friends: [Friend]?
    /// Every species ever owned (collection book).
    public var discovered: [String]?
    /// Great Migration months whose reward was already given.
    public var claimedMigrations: [String]?
    /// Trades completed.
    public var trades: Int?
    /// Wanderkin out exploring (nil in older saves).
    public var expeditions: [Expedition]?
    public var giftEggGranted = false
    /// Welcome Trail rungs already paid out (ids), and stamps earned (shown on the First Kin card).
    public var welcomeClaimed: [String]?
    public var stamps: [String]?
    /// Set once the player signs in with Apple: what the server already knows.
    public var server: ServerSync?
    /// Daily Trail streak (DailyTrail.swift).
    public var dailyTrail: DailyTrail?
    /// Today's den: wishes and touch-bond caps.
    public var denDay: DenDay?
    /// Treats in the pantry and toys in the toy box.
    public var supplies: DenSupplies?
    /// How close each pair of residents has grown.
    public var friendships: [KinPair: Int]?
    /// Steps per day and hour (WalkLog.swift): passport feats and diary pages.
    public var walkLog: WalkLog?
    /// Wanderer Passport: worn title, unseen stamps, Berry Rain best (Passport.swift). Stamps themselves live in `stamps`.
    public var passport: PassportRecord?
    /// Field Notes progress per species (FieldNotes.swift).
    public var fieldNotes: FieldNotesRecord?
    /// Kin Families tiers claimed (Families.swift).
    public var families: FamiliesRecord?
    /// Berry Rain rounds today (BerryRain.swift).
    public var berryRain: BerryRainRecord?
    /// Buddy Diary facts, one per day, last 30 days (Diary.swift).
    public var diary: [DiaryDay]?
    /// The Kinlands Journey: distance, landmarks, Ancients, caravan, rumours, postcards (Kinlands.swift).
    public var journey: JourneyRecord?

    public init(createdAt: Date) { self.createdAt = createdAt }

    public var buddy: Wanderkin? { kin.first { $0.id == buddyID } }
}

/// Things that happened during an update, for the UI to celebrate.
public enum GameEvent: Equatable {
    case eggHatched(eggID: UUID, kinID: UUID)
    case grewUp(kinID: UUID, stage: GrowthStage)
    case giftEggArrived(eggID: UUID)
    case expeditionReturned(tripID: UUID)
    case welcomeReward(rungID: String)
}

extension Wanderkin {
    mutating func apply(_ m: MorphResult) {
        morph = m.morph
        carried = m.carried
        starSeed = m.starSeed
        constellation = m.constellation
    }
}
