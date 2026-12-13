import Foundation

/// The Wanderer Passport: stamps for real-world walking feats and game milestones, each one a title you
/// can wear ("Amin · Night Owl") on your show-off cards and profile. Status you walked for, never bought.
///
/// Stamps are checked after every step sync, so non-walking feats (a trade, an Elder) show up at the next
/// refresh. Each stamp holds a one-off wallet reward, claimed in the Passport (a small "collect" moment).
/// The Welcome Trail's Trailblazer stamp shows here too.
/// PLACEHOLDER rewards and thresholds (Dec 13 2026), tune by feel.
public struct PassportStamp: Equatable, Identifiable {
    public enum Page: String, CaseIterable, Identifiable {
        case walking, streaks, collector, keeper, together
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .walking: return "On foot"
            case .streaks: return "Streaks"
            case .collector: return "Collector"
            case .keeper: return "Keeper"
            case .together: return "Together"
            }
        }
    }

    public var id: String
    /// Also the title you can wear.
    public var title: String
    public var detail: String
    public var page: Page
    public var reward: Int
    /// Stamp art: an SF Symbol name for now (hand-inked stamps later).
    public var symbol: String
}

public struct PassportRecord: Codable, Equatable {
    /// Stamps earned, in order (the Welcome Trail's `GameState.stamps` feeds Trailblazer in here).
    public var earned: [String] = []
    /// Stamps whose reward has been claimed.
    public var paid: [String] = []
    /// The stamp id whose title you're wearing.
    public var title: String?
    /// Stamps earned but not yet seen in the Passport (for a celebration).
    public var unseen: [String] = []
    /// Best Berry Rain score ever (BerryRain.swift).
    public var berryBest: Int = 0
    public init() {}
}

public enum Passport {
    /// Metres per step, same as the Great Migration.
    public static let metresPerStep = 0.75

    public static let stamps: [PassportStamp] = [
        // On foot
        .init(id: "day10k", title: "Ten Thousand", detail: "Walk 10,000 steps in one day.", page: .walking, reward: 300, symbol: "shoeprints.fill"),
        .init(id: "day20k", title: "Big Day", detail: "Walk 20,000 steps in one day.", page: .walking, reward: 800, symbol: "figure.walk.motion"),
        .init(id: "marathon", title: "Marathoner", detail: "Walk 56,000 steps in one day (a marathon, about 42 km).", page: .walking, reward: 5_000, symbol: "medal.fill"),
        .init(id: "earlybird", title: "Early Bird", detail: "Walk 1,000 steps between 4 and 7 in the morning.", page: .walking, reward: 400, symbol: "sunrise.fill"),
        .init(id: "nightowl", title: "Night Owl", detail: "Walk 1,000 steps after 9 at night.", page: .walking, reward: 400, symbol: "moon.stars.fill"),
        .init(id: "km100", title: "Hundred Club", detail: "Walk 100 km in all.", page: .walking, reward: 1_000, symbol: "map.fill"),
        .init(id: "km500", title: "Long Hauler", detail: "Walk 500 km in all.", page: .walking, reward: 3_000, symbol: "mountain.2.fill"),
        .init(id: "km1000", title: "World Wanderer", detail: "Walk 1,000 km in all.", page: .walking, reward: 8_000, symbol: "globe.americas.fill"),
        .init(id: "ancient1", title: "Giant Friend", detail: "Meet your first Ancient on the Kinlands Journey.", page: .walking, reward: 1_000, symbol: "mountain.2.circle.fill"),
        .init(id: "ancients", title: "Keeper of Legends", detail: "Meet all eight Ancients.", page: .walking, reward: 10_000, symbol: "sparkles.rectangle.stack.fill"),
        .init(id: "kinlands", title: "Kinlands Crosser", detail: "Cross the whole Kinlands, all 1,500 km.", page: .walking, reward: 15_000, symbol: "map.circle.fill"),
        // Streaks
        .init(id: "streak7", title: "Week Walker", detail: "Reach a 7-day Daily Trail streak.", page: .streaks, reward: 300, symbol: "flame.fill"),
        .init(id: "streak30", title: "Moon Walker", detail: "Reach a 30-day Daily Trail streak.", page: .streaks, reward: 1_500, symbol: "moon.fill"),
        .init(id: "streak100", title: "Centurion", detail: "Reach a 100-day Daily Trail streak.", page: .streaks, reward: 5_000, symbol: "crown.fill"),
        // Collector
        .init(id: "trailblazer", title: "Trailblazer", detail: "Finish the Welcome Trail's 5,000-step rung.", page: .collector, reward: 0, symbol: "flag.fill"),
        .init(id: "hybrid", title: "Matchmaker", detail: "Hatch your first hybrid.", page: .collector, reward: 300, symbol: "heart.circle.fill"),
        .init(id: "morph", title: "Shade Seeker", detail: "Own a Shadow or Cloud Wanderkin.", page: .collector, reward: 800, symbol: "circle.lefthalf.filled"),
        .init(id: "starlit", title: "Stargazer", detail: "Own a Starlit Eclipse.", page: .collector, reward: 3_000, symbol: "sparkles"),
        .init(id: "mythic", title: "Myth Maker", detail: "Hatch a mythic from a secret recipe.", page: .collector, reward: 3_000, symbol: "flame.circle.fill"),
        .init(id: "book25", title: "Collector", detail: "Discover 25 kinds of Wanderkin.", page: .collector, reward: 500, symbol: "book.fill"),
        .init(id: "book100", title: "Curator", detail: "Discover 100 kinds of Wanderkin.", page: .collector, reward: 2_000, symbol: "books.vertical.fill"),
        .init(id: "book200", title: "Archivist", detail: "Discover 200 kinds of Wanderkin.", page: .collector, reward: 5_000, symbol: "building.columns.fill"),
        .init(id: "bookall", title: "Kin Master", detail: "Discover every Wanderkin in the Book.", page: .collector, reward: 20_000, symbol: "star.circle.fill"),
        // Keeper
        .init(id: "elder", title: "Elder Keeper", detail: "Merge four Grown into an Elder.", page: .keeper, reward: 1_000, symbol: "tree.fill"),
        .init(id: "study1", title: "Naturalist", detail: "Fill all four Field Notes for one species.", page: .keeper, reward: 300, symbol: "magnifyingglass"),
        .init(id: "study18", title: "Field Scholar", detail: "Study 18 species.", page: .keeper, reward: 2_000, symbol: "graduationcap.fill"),
        .init(id: "study100", title: "Professor", detail: "Study 100 species.", page: .keeper, reward: 8_000, symbol: "brain.head.profile"),
        .init(id: "set1", title: "Set Builder", detail: "Complete a Kin Family or set.", page: .keeper, reward: 1_000, symbol: "square.grid.3x3.fill"),
        .init(id: "set5", title: "Grand Collector", detail: "Complete five Kin Families or sets.", page: .keeper, reward: 5_000, symbol: "square.grid.4x3.fill"),
        .init(id: "berry100", title: "Berry Champion", detail: "Score 100 in Berry Rain.", page: .keeper, reward: 300, symbol: "basket.fill"),
        // Together
        .init(id: "trade1", title: "Trader", detail: "Finish your first trade.", page: .together, reward: 300, symbol: "arrow.left.arrow.right"),
        .init(id: "trade10", title: "Market Regular", detail: "Finish 10 trades.", page: .together, reward: 1_500, symbol: "storefront.fill"),
        .init(id: "friends5", title: "Good Company", detail: "Have 5 friends.", page: .together, reward: 500, symbol: "person.3.fill"),
        .init(id: "party", title: "Pack Walker", detail: "Walk in a walking party.", page: .together, reward: 300, symbol: "figure.2"),
    ]

    public static func stamp(_ id: String) -> PassportStamp? { stamps.first { $0.id == id } }
}

extension GameEngine {
    /// Stamps whose condition holds right now (earned or not).
    public func stampConditionsMet(_ state: GameState) -> Set<String> {
        var met = Set<String>()
        let log = state.walkLog ?? WalkLog()
        if log.bestDay >= 10_000 { met.insert("day10k") }
        if log.bestDay >= 20_000 { met.insert("day20k") }
        if log.bestDay >= 56_000 { met.insert("marathon") }
        if log.days.values.contains(where: { $0.steps(inHours: 4...6) >= 1_000 }) { met.insert("earlybird") }
        if log.days.values.contains(where: { $0.steps(inHours: 21...23) >= 1_000 }) { met.insert("nightowl") }
        let km = Double(state.totalSteps) * Passport.metresPerStep / 1_000
        if km >= 100 { met.insert("km100") }
        if km >= 500 { met.insert("km500") }
        if km >= 1_000 { met.insert("km1000") }
        if let j = state.journey {
            if !j.ancientsMet.isEmpty { met.insert("ancient1") }
            if j.ancientsMet.count >= Kinlands.regions.count { met.insert("ancients") }
            if j.km >= Kinlands.totalKm - 0.001 { met.insert("kinlands") }
        }

        let best = state.dailyTrail?.best ?? 0
        if best >= 7 { met.insert("streak7") }
        if best >= 30 { met.insert("streak30") }
        if best >= 100 { met.insert("streak100") }

        if (state.stamps ?? []).contains("trailblazer") { met.insert("trailblazer") }
        let found = state.discoveredSpecies
        // Cheap checks (this runs on every step sync): anything that's not a base animal or a mythic is a hybrid.
        let mythicIDs = Set(catalog?.mythics.map(\.id) ?? [])
        if let c = catalog, found.contains(where: { !c.isBase($0) && !mythicIDs.contains($0) }) { met.insert("hybrid") }
        if state.kin.contains(where: { $0.fromEgg.isPairing && !mythicIDs.contains($0.species) }) { met.insert("hybrid") }
        if !found.isDisjoint(with: mythicIDs) { met.insert("mythic") }
        if state.kin.contains(where: { $0.morph == .shadow || $0.morph == .cloud }) { met.insert("morph") }
        if state.kin.contains(where: { $0.morph == .starlit }) { met.insert("starlit") }
        if found.count >= 25 { met.insert("book25") }
        if found.count >= 100 { met.insert("book100") }
        if found.count >= 200 { met.insert("book200") }
        if let c = catalog, found.count >= c.totalSpecies { met.insert("bookall") }

        if state.kin.contains(where: { $0.isElder == true }) { met.insert("elder") }
        let studied = studiedCount(state)
        if studied >= 1 { met.insert("study1") }
        if studied >= 18 { met.insert("study18") }
        if studied >= 100 { met.insert("study100") }
        if let c = catalog {
            let sets = completedSets(state, catalog: c)
            if sets >= 1 { met.insert("set1") }
            if sets >= 5 { met.insert("set5") }
        }
        if (state.passport?.berryBest ?? 0) >= 100 { met.insert("berry100") }

        let trades = state.trades ?? 0
        if trades >= 1 { met.insert("trade1") }
        if trades >= 10 { met.insert("trade10") }
        if (state.friends ?? []).count >= 5 { met.insert("friends5") }
        if state.partyBonusDay != nil { met.insert("party") }
        return met
    }

    /// Record every stamp whose condition now holds (rewards wait to be claimed in the Passport).
    /// Returns the ids newly earned. Called after every step sync; safe to call any time.
    @discardableResult
    public func refreshPassport(state: inout GameState) -> [String] {
        guard state.hasPickedStarter else { return [] }
        var rec = state.passport ?? PassportRecord()
        let have = Set(rec.earned)
        let met = stampConditionsMet(state)
        let new = Passport.stamps.map(\.id).filter { met.contains($0) && !have.contains($0) }
        guard !new.isEmpty else { return [] }
        rec.earned += new
        rec.unseen += new
        state.passport = rec
        return new
    }

    /// Wallet steps waiting in earned stamps.
    public func unclaimedStampRewards(_ state: GameState) -> Int {
        let rec = state.passport ?? PassportRecord()
        return rec.earned.filter { !rec.paid.contains($0) }.reduce(0) { $0 + (Passport.stamp($1)?.reward ?? 0) }
    }

    /// Pay every earned stamp's reward into the wallet. Returns the steps added.
    @discardableResult
    public func claimStampRewards(state: inout GameState) -> Int {
        let total = unclaimedStampRewards(state)
        var rec = state.passport ?? PassportRecord()
        rec.paid = rec.earned
        state.passport = rec
        state.wallet = (state.wallet ?? 0) + total
        return total
    }

    public func hasStamp(_ id: String, state: GameState) -> Bool { (state.passport?.earned ?? []).contains(id) }

    /// Wear an earned stamp's title (nil takes it off).
    public func wearTitle(_ stampID: String?, state: inout GameState) {
        if let id = stampID, !hasStamp(id, state: state) { return }
        var rec = state.passport ?? PassportRecord()
        rec.title = stampID
        state.passport = rec
    }

    /// The title you're wearing, as text ("Night Owl").
    public func wornTitle(_ state: GameState) -> String? {
        state.passport?.title.flatMap { Passport.stamp($0)?.title }
    }

    public func markStampsSeen(state: inout GameState) {
        guard state.passport?.unseen.isEmpty == false else { return }
        state.passport?.unseen = []
    }
}
