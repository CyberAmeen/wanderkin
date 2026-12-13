import Foundation

// The living den (design doc: "Your den > Living den"): every Wanderkin has a personality, a bond with
// its Wanderer that only grows, and now and then a wish. None of it touches rarity, morphs or hatching.

/// How an animal spends its time and reacts to being touched. Fixed for life.
public enum Temperament: String, Codable, CaseIterable {
    case playful, sleepy, curious, shy, bold, cuddly, grumpy, hungry, showoff, dreamy

    public var title: String { self == .showoff ? "Show-off" : rawValue.capitalized }
}

/// One tiny habit that makes an individual memorable.
public enum Quirk: String, Codable, CaseIterable {
    case chasesTail, collectsShiny, sneezesAtFlowers, humsAtNight, sleepsUpsideDown, scaredOfButterflies
    case talksToPond, staresAtMoon, stealsBuddySpot, digsHoles, wavesAtCamera, followsBiggest
    case tripsOverFeet, countsStars, hoardsBerries, dancesInRain, hatesGettingWet, napsInNest
    case guardsEggs, howlsAtSunset, rollsInLeaves, copiesNeighbour, hidesTreats, groomsFriends
    case victorySpin, fallsAsleepWalking, spookedByShadow, wakesFirst, staysUpLatest, lovesLantern

    public var title: String {
        switch self {
        case .chasesTail: "Chases its own tail"
        case .collectsShiny: "Collects shiny things"
        case .sneezesAtFlowers: "Sneezes at flowers"
        case .humsAtNight: "Hums at night"
        case .sleepsUpsideDown: "Sleeps upside down"
        case .scaredOfButterflies: "Scared of butterflies"
        case .talksToPond: "Talks to the pond"
        case .staresAtMoon: "Stares at the moon"
        case .stealsBuddySpot: "Steals the buddy's spot"
        case .digsHoles: "Digs holes"
        case .wavesAtCamera: "Waves at the camera"
        case .followsBiggest: "Follows the biggest kin"
        case .tripsOverFeet: "Trips over its own feet"
        case .countsStars: "Counts stars"
        case .hoardsBerries: "Hoards berries"
        case .dancesInRain: "Dances in the rain"
        case .hatesGettingWet: "Hates getting wet"
        case .napsInNest: "Naps in the nest"
        case .guardsEggs: "Guards the eggs"
        case .howlsAtSunset: "Howls at sunset"
        case .rollsInLeaves: "Rolls in leaves"
        case .copiesNeighbour: "Copies whoever's next to it"
        case .hidesTreats: "Hides treats"
        case .groomsFriends: "Grooms its friends"
        case .victorySpin: "Does a victory spin"
        case .fallsAsleepWalking: "Falls asleep mid-walk"
        case .spookedByShadow: "Spooked by its own shadow"
        case .wakesFirst: "Always wakes up first"
        case .staysUpLatest: "Stays up latest"
        case .lovesLantern: "Loves the lantern"
        }
    }
}

/// Where an animal most loves being petted. Found by petting, then shown on its card.
public enum SweetSpot: String, Codable, CaseIterable {
    case head, chin, back, tail
    public var title: String { self == .tail ? "tail scratches" : "\(rawValue) scratches" }
}

/// Treats and toys known to the den (prices and art live in the app's data; Core only needs the ids).
public enum DenTreat: String, Codable, CaseIterable { case berries, fish, honey, seeds, mushrooms, acorns, starfruit }
public enum DenToy: String, Codable, CaseIterable { case ball, yarn, featherWand, stick, bubbles, top }

public struct Personality: Codable, Equatable {
    public enum Like: String, Codable, CaseIterable { case sweetSpot, treat, toy, decor }

    public var temperament: Temperament
    public var quirk: Quirk
    public var sweetSpot: SweetSpot
    public var favoriteTreat: DenTreat
    public var favoriteToy: DenToy
    /// A decor item id from decor.json.
    public var favoriteDecor: String
    /// Likes the player has found out so far (they fill in on the card).
    public var discovered: [Like]?

    public func knows(_ like: Like) -> Bool { discovered?.contains(like) ?? false }

    public init(temperament: Temperament, quirk: Quirk, sweetSpot: SweetSpot, favoriteTreat: DenTreat,
                favoriteToy: DenToy, favoriteDecor: String, discovered: [Like]? = nil) {
        self.temperament = temperament
        self.quirk = quirk
        self.sweetSpot = sweetSpot
        self.favoriteTreat = favoriteTreat
        self.favoriteToy = favoriteToy
        self.favoriteDecor = favoriteDecor
        self.discovered = discovered
    }

    /// Decor items an animal can have as its favourite (the launch decor list).
    public static let decorIDs = ["flower_patch", "rock", "mushroom_ring", "bush", "food_bowl",
                                  "bed_cushion", "lantern", "bench", "small_tree", "pond"]

    /// Temperaments each base species leans toward (weighted 3:1 over the rest, never locked).
    public static let leanings: [String: [Temperament]] = [
        "fox": [.bold], "raccoon": [.hungry], "rabbit": [.shy], "squirrel": [.playful, .hungry],
        "cat": [.grumpy, .sleepy], "crow": [.curious, .showoff], "owl": [.dreamy], "bat": [.curious, .dreamy],
        "otter": [.playful], "hedgehog": [.shy], "deer": [.shy, .dreamy], "bear": [.cuddly, .hungry],
        "red_panda": [.playful, .cuddly], "axolotl": [.dreamy], "sea_turtle": [.sleepy],
        "eagle": [.bold, .showoff], "snow_leopard": [.bold, .grumpy], "pangolin": [.shy, .cuddly],
    ]

    /// Roll a personality. `lean` = the base species involved (the animal itself, or a hybrid's parents);
    /// hybrids take each parent's temperament 40% of the time and roll fresh 20%. Quirks and likes are always fresh.
    public static func roll<R: RandomNumberGenerator>(lean: [String], parents: [Personality] = [], rng: inout R) -> Personality {
        let temperament: Temperament
        let r = Double.random(in: 0..<1, using: &rng)
        if parents.count == 2, r < 0.8 {
            temperament = parents[r < 0.4 ? 0 : 1].temperament
        } else {
            let leaning = Set(lean.flatMap { leanings[$0] ?? [] })
            let weights = Temperament.allCases.map { leaning.contains($0) ? 3 : 1 }
            var pick = Int.random(in: 0..<weights.reduce(0, +), using: &rng)
            var chosen = Temperament.allCases[0]
            for (t, w) in zip(Temperament.allCases, weights) {
                if pick < w { chosen = t; break }
                pick -= w
            }
            temperament = chosen
        }
        return Personality(temperament: temperament,
                           quirk: Quirk.allCases.randomElement(using: &rng)!,
                           sweetSpot: SweetSpot.allCases.randomElement(using: &rng)!,
                           favoriteTreat: DenTreat.allCases.randomElement(using: &rng)!,
                           favoriteToy: DenToy.allCases.randomElement(using: &rng)!,
                           favoriteDecor: decorIDs.randomElement(using: &rng)!)
    }

    /// A stable seed from an animal's id, so a personality rolled for an old save is the same on every phone.
    public static func seed(for id: UUID) -> UInt64 {
        withUnsafeBytes(of: id.uuid) { raw in
            raw.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) } ^ raw.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        }
    }
}

/// How an animal's temperament weights what it does next in the den (relative weights, not odds).
public struct DenBehaviour: Equatable {
    public var wander: Double, nap: Double, play: Double, visit: Double, gesture: Double, hide: Double, pose: Double

    public static func weights(_ t: Temperament?) -> DenBehaviour {
        var b = DenBehaviour(wander: 3, nap: 1, play: 1, visit: 1, gesture: 4, hide: 0, pose: 0)
        switch t {
        case .playful?: b.play = 4; b.wander = 4
        case .sleepy?: b.nap = 5; b.wander = 1.5
        case .curious?: b.wander = 5; b.gesture = 5
        case .shy?: b.hide = 3; b.visit = 0.5
        case .bold?: b.pose = 2; b.wander = 4
        case .cuddly?: b.visit = 4; b.nap = 2
        case .grumpy?: b.visit = 0.5; b.gesture = 5; b.play = 0.5
        case .hungry?: b.gesture = 5; b.wander = 2
        case .showoff?: b.pose = 3; b.play = 2
        case .dreamy?: b.gesture = 6; b.wander = 2
        case nil: break
        }
        return b
    }
}

// MARK: Bond

/// The bond between a Wanderer and one animal: 0 to 10 hearts, it only goes up.
/// Most of it comes from walking together; touch adds a little each day, capped so nobody farms by tapping.
public enum Bond {
    /// Points needed for hearts 1...10 (placeholder curve).
    public static let thresholds = [20, 60, 150, 300, 550, 900, 1_400, 2_100, 3_200, 5_000]
    public static let stepsPerPoint = 500
    public static let touchCapPerDay = 20
    public static let wishPoints = 10

    public static func hearts(points: Int) -> Int { thresholds.filter { points >= $0 }.count }

    /// Points still needed for the next heart (nil at 10 hearts).
    public static func toNextHeart(points: Int) -> Int? { thresholds.first { $0 > points }.map { $0 - points } }
}

extension Wanderkin {
    /// Total bond points: walking together plus touch, play and wishes.
    public var bond: Int {
        (bondPoints ?? 0) + max(0, stepsTogether - (bondStepBase ?? 0)) / Bond.stepsPerPoint
    }
    public var hearts: Int { Bond.hearts(points: bond) }
}

/// Where the player last left an animal in the den (it hangs out there).
public struct DenSpot: Codable, Equatable {
    public var x: Double
    public var depth: Double
    public init(x: Double, depth: Double) { self.x = min(1, max(0, x)); self.depth = min(1, max(0, depth)) }
}

// MARK: Wishes

/// Something an animal would love today. Granting one gives bond and a little step currency; unmet ones
/// simply change tomorrow (no guilt).
public struct Wish: Codable, Equatable, Identifiable {
    public enum Kind: Codable, Equatable {
        case pet(SweetSpot)
        case treat(DenTreat)
        case nap
        case pond
        case sitWith(UUID)
        case play(DenToy)
        case walk(steps: Int)
        case photo

        /// Step-currency reward (placeholder).
        public var reward: Int {
            switch self {
            case .walk: 150
            case .sitWith, .play: 100
            case .pond, .photo, .treat: 75
            case .pet, .nap: 50
            }
        }
    }

    public var id: UUID
    public var kinID: UUID
    public var kind: Kind
    public var granted: Bool = false

    public init(id: UUID = UUID(), kinID: UUID, kind: Kind, granted: Bool = false) {
        self.id = id
        self.kinID = kinID
        self.kind = kind
        self.granted = granted
    }
}

public struct DenDay: Codable, Equatable {
    /// Day key (yyyy-MM-dd, local).
    public var day: String
    public var wishes: [Wish]
    /// Touch bond already given today, per animal (capped by Bond.touchCapPerDay).
    public var touched: [UUID: Int]
    /// Buddy steps at the start of the day, for walk wishes.
    public var buddyStepsAtStart: [UUID: Int]?
    /// Animals that had a treat today (mood).
    public var fed: Set<UUID>?
    /// Friendship already earned today, per pair (capped).
    public var friendship: [KinPair: Int]?

    public init(day: String, wishes: [Wish] = [], touched: [UUID: Int] = [:]) {
        self.day = day
        self.wishes = wishes
        self.touched = touched
    }
}

public enum DenTouch: Equatable {
    case tap, boop, pet, sweetSpot, play, treat(DenTreat), toy(DenToy)
    public var points: Int {
        switch self {
        case .tap, .boop: 0
        case .pet: 1
        case .play, .toy: 2
        case .sweetSpot, .treat: 3
        }
    }
}

extension GameEngine {
    public static let maxWishesPerDay = 3

    /// Today's den state, starting a new day (fresh wishes, touch caps reset) when the date changes.
    /// `allowed` limits wishes to what the den can do so far (no wish for a toy the game doesn't have yet).
    @discardableResult
    public func denDay<R: RandomNumberGenerator>(state: inout GameState, now: Date, calendar: Calendar = .current,
                                                 allowed: (Wish.Kind) -> Bool = { _ in true }, rng: inout R) -> DenDay {
        let key = DayKey.of(now, calendar: calendar)
        if let d = state.denDay, d.day == key { return d }
        var day = DenDay(day: key)
        let home = state.kin.filter { !awayKin(state).contains($0.id) }
        let count = min(home.count, Int.random(in: 1...Self.maxWishesPerDay, using: &rng))
        for kin in home.shuffled(using: &rng).prefix(count) {
            guard let kind = wishKind(for: kin, among: home, allowed: allowed, rng: &rng) else { continue }
            day.wishes.append(Wish(kinID: kin.id, kind: kind))
        }
        day.buddyStepsAtStart = Dictionary(uniqueKeysWithValues: day.wishes.compactMap { (w: Wish) -> (UUID, Int)? in
            guard case .walk = w.kind, let k = state.kin.first(where: { $0.id == w.kinID }) else { return nil }
            return (k.id, k.stepsTogether)
        })
        state.denDay = day
        return day
    }

    /// A wish that fits the animal: its temperament nudges which kinds come up.
    func wishKind<R: RandomNumberGenerator>(for kin: Wanderkin, among home: [Wanderkin],
                                            allowed: (Wish.Kind) -> Bool = { _ in true }, rng: inout R) -> Wish.Kind? {
        let p = kin.personality
        var options: [(Wish.Kind, Int)] = [
            (.pet(p?.sweetSpot ?? .head), 3), (.treat(p?.favoriteTreat ?? .berries), 3), (.play(p?.favoriteToy ?? .ball), 2),
            (.nap, 1), (.pond, 1), (.walk(steps: 3_000), 2), (.photo, 1),
        ]
        if let friend = home.filter({ $0.id != kin.id }).randomElement(using: &rng) { options.append((.sitWith(friend.id), 2)) }
        func boost(_ match: (Wish.Kind) -> Bool, by n: Int) {
            for i in options.indices where match(options[i].0) { options[i].1 += n }
        }
        switch p?.temperament {
        case .playful?: boost({ if case .play = $0 { true } else { false } }, by: 4)
        case .sleepy?: boost({ $0 == .nap }, by: 4)
        case .curious?: boost({ $0 == .pond }, by: 3)
        case .cuddly?: boost({ if case .pet = $0 { true } else if case .sitWith = $0 { true } else { false } }, by: 3)
        case .hungry?: boost({ if case .treat = $0 { true } else { false } }, by: 5)
        case .showoff?, .bold?: boost({ $0 == .photo }, by: 4)
        case .dreamy?: boost({ $0 == .pond || $0 == .nap }, by: 2)
        case .shy?, .grumpy?, nil: break
        }
        options = options.filter { allowed($0.0) }
        let total = options.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return nil }
        var pick = Int.random(in: 0..<total, using: &rng)
        for (kind, w) in options {
            if pick < w { return kind }
            pick -= w
        }
        return options.first?.0
    }

    /// Touch, play or feed an animal: adds bond within today's cap and discovers likes it reveals.
    /// Returns the bond points actually added.
    @discardableResult
    public func touch(_ kinID: UUID, _ how: DenTouch, state: inout GameState, now: Date,
                      calendar: Calendar = .current) -> Int {
        guard let i = state.kin.firstIndex(where: { $0.id == kinID }) else { return 0 }
        var rng = SystemRandomNumberGenerator()
        var day = denDay(state: &state, now: now, calendar: calendar, rng: &rng)
        let used = day.touched[kinID] ?? 0
        let added = max(0, min(how.points, Bond.touchCapPerDay - used))
        day.touched[kinID] = used + added
        state.denDay = day
        state.kin[i].bondPoints = (state.kin[i].bondPoints ?? 0) + added
        if var p = state.kin[i].personality {
            let found: Personality.Like? = switch how {
            case .sweetSpot: .sweetSpot
            case .treat(let t) where t == p.favoriteTreat: .treat
            case .toy(let t) where t == p.favoriteToy: .toy
            default: nil
            }
            if let found, !p.knows(found) { p.discovered = (p.discovered ?? []) + [found] }
            state.kin[i].personality = p
        }
        return added
    }

    /// The player found out an animal's favourite decor (e.g. it lit up when dropped next to it).
    public func discoverFavoriteDecor(_ kinID: UUID, state: inout GameState) {
        guard let i = state.kin.firstIndex(where: { $0.id == kinID }), var p = state.kin[i].personality,
              !p.knows(.decor) else { return }
        p.discovered = (p.discovered ?? []) + [.decor]
        state.kin[i].personality = p
    }

    /// Grant one of today's wishes: bond and a step-currency reward. Returns the reward, nil if it wasn't open.
    @discardableResult
    public func grantWish(_ wishID: UUID, state: inout GameState) -> Int? {
        guard var day = state.denDay, let w = day.wishes.firstIndex(where: { $0.id == wishID && !$0.granted }),
              let k = state.kin.firstIndex(where: { $0.id == day.wishes[w].kinID }) else { return nil }
        let wish = day.wishes[w]
        if case .walk(let steps) = wish.kind {
            let start = day.buddyStepsAtStart?[wish.kinID] ?? state.kin[k].stepsTogether
            guard state.kin[k].stepsTogether - start >= steps else { return nil }
        }
        day.wishes[w].granted = true
        state.denDay = day
        state.kin[k].bondPoints = (state.kin[k].bondPoints ?? 0) + Bond.wishPoints
        state.wallet = (state.wallet ?? 0) + wish.kind.reward
        return wish.kind.reward
    }

    /// Open wishes that something the player just did would grant (the app calls this after each den action).
    public func wishesMatching(_ kinID: UUID, _ kind: Wish.Kind, state: GameState) -> [Wish] {
        (state.denDay?.wishes ?? []).filter { w in
            guard !w.granted, w.kinID == kinID else { return false }
            switch (w.kind, kind) {
            case (.pet, .pet): return true // any petting counts; the sweet spot just feels better
            default: return w.kind == kind
            }
        }
    }

    /// Remember where the player left an animal.
    public func setRestSpot(_ kinID: UUID, x: Double, depth: Double, state: inout GameState) {
        guard let i = state.kin.firstIndex(where: { $0.id == kinID }) else { return }
        state.kin[i].restSpot = DenSpot(x: x, depth: depth)
    }

    /// Personality for a newly hatched or given animal (seeded from its id so it never consumes hatch randomness).
    func rollPersonality(for kin: Wanderkin, state: GameState) -> Personality {
        var rng = SeededRandom(seed: Personality.seed(for: kin.id))
        let parents = (kin.parentIDs ?? []).compactMap { id in state.kin.first { $0.id == id }?.personality }
        let lean = kin.parentSpecies ?? [kin.species]
        return Personality.roll(lean: lean, parents: parents.count == 2 ? parents : [], rng: &rng)
    }
}
