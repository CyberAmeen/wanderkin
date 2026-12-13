import Foundation

// The Kinlands Journey (Dec 13 2026, "five grand ideas"): every real step walks your Wanderer across an
// invented continent of 8 regions, about 1,500 km (6 to 7 months at 10,000 steps a day). Landmarks every
// 5 to 8 km, a title card for each new region, and at the end of every region an Ancient: a colossal
// creature that walks beside you for the last 20 km and leaves a blessing. Never caught, never sold.
// The world was decided by Amin (Dec 8: an invented continent, not the real Earth). PLACEHOLDER numbers.

public struct Ancient: Equatable, Identifiable {
    public var id: String
    public var name: String
    /// What it is, in one line ("a tortoise carrying a meadow on its shell").
    public var looks: String
    /// The legend (mythic id) it remembers: meeting it gives that mythic's last rumour.
    public var legend: String
    /// Placeholder picture until the big paintings exist.
    public var emoji: String
}

public struct KinlandsRegion: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var blurb: String
    public var lengthKm: Double
    /// Animals at home here (a place, never a type: this is flavour on the map and in postcards).
    public var homeAnimals: [String]
    public var ancient: Ancient
    /// Words for landmark names, and short lines of lore.
    var adjectives: [String]
    var nouns: [String]
    var lore: [String]
    /// The treat this region's landmarks hand out.
    public var treat: DenTreat
}

public struct Landmark: Equatable, Identifiable {
    /// Position along the whole journey, 0-based.
    public var id: Int
    public var regionID: String
    public var name: String
    public var atKm: Double
    public var lore: String
}

public enum Kinlands {
    public static let metresPerStep = 0.75
    /// The Ancient walks beside you for this last stretch of its region.
    public static let ancientWalkKm = 20.0
    public static let blessingDays = 7
    /// Blessing: morph and Starlit odds ×1.5 (combined with sky events by taking the higher).
    public static let blessingBoost = SkyBoost(shadow: 1.5, cloud: 1.5, starlit: 1.5)

    public static let regions: [KinlandsRegion] = [
        KinlandsRegion(id: "hearthmeadow", name: "Hearthmeadow", blurb: "Rolling fields and stone walls, where every journey starts.",
                       lengthKm: 120, homeAnimals: ["rabbit", "squirrel", "hedgehog", "deer"],
                       ancient: Ancient(id: "oldshell", name: "Old Shell", looks: "a tortoise carrying a whole meadow on its back",
                                        legend: "thunderbird", emoji: "🐢"),
                       adjectives: ["Clover", "Haybale", "Mossy", "Windy", "Sleepy", "Golden", "Crooked", "Dandelion", "Sunny", "Hedgerow"],
                       nouns: ["Stile", "Well", "Windmill", "Bridge", "Hill", "Barn", "Pond", "Gate", "Orchard", "Stone"],
                       lore: ["Someone left a bowl of berries on the wall. It's still warm.",
                              "The grass here grows in spirals. Old Shell slept here once.",
                              "A weathervane points the way you're walking, whichever way that is.",
                              "Rabbits have worn a path into the hill. You follow it."],
                       treat: .seeds),
        KinlandsRegion(id: "lanternrow", name: "Lanternrow", blurb: "An old town of rooftops and alleys, always at dusk.",
                       lengthKm: 160, homeAnimals: ["cat", "raccoon", "crow", "bat"],
                       ancient: Ancient(id: "lamplighter", name: "The Lamplighter", looks: "a moth as big as a cathedral, its wings glowing like street lamps",
                                        legend: "mothman", emoji: "🦋"),
                       adjectives: ["Lantern", "Crooked", "Copper", "Chimney", "Velvet", "Cobble", "Midnight", "Tin", "Rooftop", "Inkwell"],
                       nouns: ["Alley", "Clocktower", "Market", "Steps", "Arch", "Bell", "Square", "Rooftops", "Fountain", "Lane"],
                       lore: ["Every lamp here is lit, and nobody has ever seen who lights them.",
                              "A cat watches you from a windowsill and decides you may pass.",
                              "Crows trade shiny buttons on the rooftops at sunset.",
                              "The clock strikes thirteen. Nobody here seems surprised."],
                       treat: .fish),
        KinlandsRegion(id: "emberwood", name: "Emberwood", blurb: "An autumn forest that never loses its red leaves.",
                       lengthKm: 180, homeAnimals: ["fox", "redpanda"],
                       ancient: Ancient(id: "cinderstag", name: "Cinderstag", looks: "a stag whose antlers are a whole grove of burning-red trees",
                                        legend: "phoenix", emoji: "🦌"),
                       adjectives: ["Ember", "Rust", "Maple", "Smouldering", "Amber", "Copperleaf", "Foxfire", "Ashen", "Crimson", "Glowing"],
                       nouns: ["Hollow", "Glade", "Stump", "Ring", "Creek", "Burrow", "Thicket", "Path", "Arch", "Den"],
                       lore: ["The leaves are warm to the touch, but nothing here ever burns.",
                              "Fox tracks circle the clearing three times, then vanish.",
                              "A red panda naps in a fork of the tree, exactly where you'd want to nap.",
                              "Sparks drift upward from the moss like slow fireflies."],
                       treat: .mushrooms),
        KinlandsRegion(id: "oldthicket", name: "Old Thicket", blurb: "Ancient, mossy, huge trees older than the roads.",
                       lengthKm: 190, homeAnimals: ["bear", "owl"],
                       ancient: Ancient(id: "mossback", name: "Mossback", looks: "a sleeping bear so big that a hill has grown on it",
                                        legend: "griffin", emoji: "🐻"),
                       adjectives: ["Hollow", "Ancient", "Whispering", "Root", "Owl's", "Mossgreen", "Gnarled", "Fern", "Shadowed", "Elder"],
                       nouns: ["Oak", "Root Bridge", "Stump", "Cave", "Spring", "Glen", "Log", "Canopy", "Stone Circle", "Trunk"],
                       lore: ["An owl asks who you are. You're not sure it wants an answer.",
                              "The hill ahead rises and falls, very slowly, like breathing.",
                              "Honey drips from a hollow high above. The bees don't mind you.",
                              "These trees were old when the Ancients were young."],
                       treat: .honey),
        KinlandsRegion(id: "mosslight", name: "Mosslight Marsh", blurb: "Glowing reeds and still, mirror-flat water.",
                       lengthKm: 200, homeAnimals: ["axolotl", "otter"],
                       ancient: Ancient(id: "glowmother", name: "The Glowmother", looks: "an axolotl the size of a lake, her frills like weeping willows",
                                        legend: "ahuizotl", emoji: "🦎"),
                       adjectives: ["Glowing", "Misty", "Lily", "Reed", "Silver", "Murky", "Drifting", "Willow", "Moonlit", "Bubbling"],
                       nouns: ["Pool", "Boardwalk", "Islet", "Ferry", "Reeds", "Lantern Buoy", "Stepping Stones", "Weir", "Pond", "Inlet"],
                       lore: ["The reeds light up one by one as you pass, then go dark behind you.",
                              "An otter floats on its back and waves. You wave back.",
                              "Something below the water is watching. It seems friendly.",
                              "A small hand reaches out of the water, takes a pebble, and is gone."],
                       treat: .fish),
        KinlandsRegion(id: "saltglass", name: "Saltglass Coast", blurb: "Tide pools, sea stacks and glassy green waves.",
                       lengthKm: 210, homeAnimals: ["seaturtle"],
                       ancient: Ancient(id: "skyhull", name: "Skyhull", looks: "a whale that swims through the clouds above the sea",
                                        legend: "nessie", emoji: "🐋"),
                       adjectives: ["Saltglass", "Tidal", "Shell", "Coral", "Driftwood", "Foamy", "Seaglass", "Gull's", "Sunken", "Pearl"],
                       nouns: ["Cove", "Sea Stack", "Lighthouse", "Pier", "Tide Pool", "Dune", "Wreck", "Cliff", "Beach", "Grotto"],
                       lore: ["A shadow passes over the beach. You look up: it's a whale, very high, very slow.",
                              "Sea turtles have drawn patterns in the sand that look a lot like a map.",
                              "The tide pools are full of tiny glowing stars.",
                              "You find a bottle with a message inside. It just says: keep walking."],
                       treat: .fish),
        KinlandsRegion(id: "frostspine", name: "Frostspine Peaks", blurb: "High, cold mountains where the air rings like a bell.",
                       lengthKm: 220, homeAnimals: ["snowleopard", "eagle"],
                       ancient: Ancient(id: "whitewatcher", name: "The White Watcher", looks: "a snow leopard as long as a mountain ridge, its tail a river of snow",
                                        legend: "kitsune", emoji: "🐆"),
                       adjectives: ["Frost", "Eagle's", "Howling", "Crystal", "Snowcap", "Silent", "Glacier", "Starlit", "Windworn", "Icicle"],
                       nouns: ["Pass", "Peak", "Shrine", "Ledge", "Cairn", "Hut", "Bridge", "Col", "Falls", "Spire"],
                       lore: ["An eagle circles once over your head, then lets you climb.",
                              "Paw prints as wide as a road cross the snow, and the ridge moves.",
                              "Nine lanterns hang at a mountain shrine. One of them is always lit.",
                              "Up here the stars feel close enough to catch."],
                       treat: .berries),
        KinlandsRegion(id: "dustbloom", name: "Dustbloom Scrub", blurb: "Warm red scrubland with termite towers and wild flowers.",
                       lengthKm: 220, homeAnimals: ["pangolin"],
                       ancient: Ancient(id: "dunescale", name: "Dunescale", looks: "a pangolin whose plates are red rock mesas",
                                        legend: "dragon", emoji: "🦔"),
                       adjectives: ["Red", "Dusty", "Blooming", "Sunbaked", "Thorn", "Mesa", "Sandy", "Painted", "Copper", "Twilight"],
                       nouns: ["Mesa", "Termite Tower", "Arroyo", "Oasis", "Canyon", "Rock Arch", "Outcrop", "Wash", "Butte", "Spring"],
                       lore: ["The termite towers hum when the wind blows through them.",
                              "A mesa in the distance rolls over, slowly, and goes back to sleep.",
                              "After rain, the whole scrub blooms at once. You're lucky: it rained.",
                              "Old scales, each as big as a door, lie half-buried in the sand."],
                       treat: .acorns),
    ]

    public static var totalKm: Double { regions.reduce(0) { $0 + $1.lengthKm } }

    /// Where each region starts (km from the very beginning).
    public static func startKm(of regionID: String) -> Double {
        var km = 0.0
        for r in regions { if r.id == regionID { return km }; km += r.lengthKm }
        return km
    }

    public static func region(_ id: String) -> KinlandsRegion? { regions.first { $0.id == id } }

    public static func region(atKm km: Double) -> KinlandsRegion {
        var start = 0.0
        for r in regions {
            if km < start + r.lengthKm { return r }
            start += r.lengthKm
        }
        return regions[regions.count - 1]
    }

    /// Every landmark, generated once from fixed seeds (the same on every phone): one every 5 to 8 km,
    /// never inside a region's last stretch, where the Ancient is.
    public static let landmarks: [Landmark] = {
        var out: [Landmark] = []
        var start = 0.0
        for r in regions {
            var rng = SeededRandom(seed: DiaryWriter.seed("kinlands-" + r.id))
            var names = Set<String>()
            var km = start + 2.5
            let stop = start + r.lengthKm - ancientWalkKm
            while km < stop {
                let a = Int(rng.next() % UInt64(r.adjectives.count))
                let b = Int(rng.next() % UInt64(r.nouns.count))
                // Take the first unused name from a random starting point, so every name is unique.
                var name = ""
                for k in 0..<(r.adjectives.count * r.nouns.count) {
                    let ai = (a + k / r.nouns.count) % r.adjectives.count
                    let ni = (b + k) % r.nouns.count
                    name = "\(r.adjectives[ai]) \(r.nouns[ni])"
                    if !names.contains(name) { break }
                }
                names.insert(name)
                let lore = r.lore[Int(rng.next() % UInt64(r.lore.count))]
                out.append(Landmark(id: out.count, regionID: r.id, name: "The " + name, atKm: (km * 10).rounded() / 10, lore: lore))
                km += 5 + Double(rng.next() % 3001) / 1000   // 5.0 to 8.0 km
            }
            start += r.lengthKm
        }
        return out
    }()

    /// Distance in human terms, for the map header ("You've walked the length of Manhattan").
    public static let comparisons: [(km: Double, text: String)] = [
        (8.8, "the height of Mount Everest"),
        (21.6, "the length of Manhattan"),
        (42.2, "a marathon"),
        (100, "a hundred kilometres"),
        (446, "the length of the Grand Canyon"),
        (1_407, "Land's End to John o' Groats"),
    ]

    public static func comparison(forKm km: Double) -> String? {
        comparisons.last { km >= $0.km }?.text
    }
}

/// A postcard a Wanderkin sent home from a landmark trip.
public struct Postcard: Codable, Equatable, Identifiable {
    public var id: UUID
    public var landmark: Int
    public var kinID: UUID
    public var species: String
    public var kinName: String?
    public var sentAt: Date
}

/// Your journey across the Kinlands (nil until you set out from the map).
public struct JourneyRecord: Codable, Equatable {
    public var startedAt: Date
    /// Walked distance since setting out (party bonus never counts).
    public var metres: Double = 0
    /// Landmarks whose finds you've collected (they're collected in order, so a count is enough).
    public var collected: Int = 0
    /// Region arrivals (not the first region) and Ancients met, in order.
    public var arrived: [String] = []
    public var ancientsMet: [String] = []
    /// Region arrivals whose reward is still waiting to be collected.
    public var arrivalsUnpaid: [String] = []
    /// New arrivals and Ancients for a title card (UI clears them when shown).
    public var unseen: [String] = []
    /// The last Ancient's blessing lasts until this moment.
    public var blessingUntil: Date?
    /// Up to 5 Wanderkin following your buddy across the map.
    public var caravan: [UUID] = []
    /// Legend rumour ids heard ("phoenix.1").
    public var rumours: [String] = []
    public var postcards: [Postcard] = []

    public init(startedAt: Date) { self.startedAt = startedAt }

    public var km: Double { metres / 1_000 }
}

/// Where a Wanderkin has been with you (travels with it, like its history).
public struct KinTravels: Codable, Equatable {
    public var km: Double = 0
    public var regions: [String] = []
    public var ancients: [String] = []
    public init() {}
}

public struct KinlandsBalance: Codable, Equatable {
    public var landmarkReward = 150
    /// Every this-many landmarks also gives the region's treat.
    public var treatEvery = 3
    public var arrivalReward = 2_000
    public var maxCaravan = 5
    public init() {}
}

/// What collecting landmark finds paid.
public struct JourneyFinds: Equatable {
    public var landmarks: [Landmark] = []
    public var steps = 0
    public var treats: [DenTreat: Int] = [:]
}

public enum JourneyMoment: Equatable {
    case arrived(region: String)
    case metAncient(id: String)
}

extension GameEngine {
    /// Set out from Hearthmeadow (from the map screen). Distance counts from here.
    public func startJourney(state: inout GameState, now: Date) {
        guard state.journey == nil else { return }
        state.journey = JourneyRecord(startedAt: now)
    }

    /// Landmarks you've passed so far.
    public func landmarksReached(_ state: GameState) -> [Landmark] {
        guard let j = state.journey else { return [] }
        return Kinlands.landmarks.filter { $0.atKm <= j.km }
    }

    public func nextLandmark(_ state: GameState) -> Landmark? {
        guard let j = state.journey else { return Kinlands.landmarks.first }
        return Kinlands.landmarks.first { $0.atKm > j.km }
    }

    /// Steps still to walk to the next landmark.
    public func stepsToNextLandmark(_ state: GameState) -> Int? {
        guard let next = nextLandmark(state) else { return nil }
        let metres = next.atKm * 1_000 - (state.journey?.metres ?? 0)
        return Int((metres / Kinlands.metresPerStep).rounded(.up))
    }

    public func isBlessed(_ state: GameState, now: Date) -> Bool {
        guard let until = state.journey?.blessingUntil else { return false }
        return now < until
    }

    /// Move the journey (called from `addSteps` with walked steps). Returns region arrivals and Ancients met.
    @discardableResult
    func advanceJourney(_ n: Int, state: inout GameState, now: Date) -> [JourneyMoment] {
        guard var j = state.journey, n > 0 else { return [] }
        let before = j.km
        let added = Double(n) * Kinlands.metresPerStep
        j.metres = min(j.metres + added, Kinlands.totalKm * 1_000)
        let after = j.km
        var moments: [JourneyMoment] = []
        var start = 0.0
        for r in Kinlands.regions {
            let end = start + r.lengthKm
            if start > 0, before < start, after >= start, !j.arrived.contains(r.id) {
                j.arrived.append(r.id)
                j.arrivalsUnpaid.append(r.id)
                j.unseen.append(r.id)
                moments.append(.arrived(region: r.id))
            }
            if before < end, after >= end, !j.ancientsMet.contains(r.ancient.id) {
                j.ancientsMet.append(r.ancient.id)
                j.unseen.append(r.ancient.id)
                j.blessingUntil = now.addingTimeInterval(Double(Kinlands.blessingDays) * 86_400)
                let last = "\(r.ancient.legend).3"
                if !j.rumours.contains(last) { j.rumours.append(last) }
                moments.append(.metAncient(id: r.ancient.id))
            }
            start = end
        }
        // Earlier rumours turn up at landmarks (see Legends.swift).
        for l in Kinlands.landmarks where l.atKm > before && l.atKm <= after {
            if let r = Legends.rumourAt(landmark: l.id), !j.rumours.contains(r) { j.rumours.append(r) }
        }
        state.journey = j

        // The buddy and the caravan travel too: each remembers the distance, regions and Ancients.
        let travellers = Set(j.caravan + [state.buddyID].compactMap { $0 }).subtracting(awayKin(state))
        for i in state.kin.indices where travellers.contains(state.kin[i].id) {
            var t = state.kin[i].travels ?? KinTravels()
            t.km += added / 1_000
            if t.regions.isEmpty { t.regions.append(Kinlands.region(atKm: before).id) }
            for m in moments {
                switch m {
                case let .arrived(region): if !t.regions.contains(region) { t.regions.append(region) }
                case let .metAncient(id): if !t.ancients.contains(id) { t.ancients.append(id) }
                }
            }
            state.kin[i].travels = t
        }
        return moments
    }

    /// Collect every passed landmark's finds and every region arrival reward.
    @discardableResult
    public func collectJourneyFinds(state: inout GameState, rules: KinlandsBalance = .init()) -> JourneyFinds {
        guard var j = state.journey else { return JourneyFinds() }
        var finds = JourneyFinds()
        let reached = landmarksReached(state)
        for l in reached.dropFirst(j.collected) {
            finds.landmarks.append(l)
            finds.steps += rules.landmarkReward
            if (l.id + 1) % rules.treatEvery == 0, let t = Kinlands.region(l.regionID)?.treat { finds.treats[t, default: 0] += 1 }
        }
        j.collected = reached.count
        finds.steps += j.arrivalsUnpaid.count * rules.arrivalReward
        j.arrivalsUnpaid = []
        state.journey = j
        state.wallet = (state.wallet ?? 0) + finds.steps
        if !finds.treats.isEmpty {
            var s = state.supplies ?? DenSupplies()
            for (t, c) in finds.treats { s.treats[t, default: 0] += c }
            state.supplies = s
        }
        return finds
    }

    /// Steps waiting at passed landmarks and arrivals.
    public func journeyFindsWaiting(_ state: GameState, rules: KinlandsBalance = .init()) -> Int {
        guard let j = state.journey else { return 0 }
        return max(0, landmarksReached(state).count - j.collected) * rules.landmarkReward + j.arrivalsUnpaid.count * rules.arrivalReward
    }

    // MARK: Caravan

    public enum CaravanError: Error, Equatable { case notOwned, isBuddy, full, notStarted }

    /// Add or remove a Wanderkin from the caravan that follows your buddy. nil = done.
    @discardableResult
    public func setInCaravan(_ kinID: UUID, _ on: Bool, rules: KinlandsBalance = .init(),
                             state: inout GameState) -> CaravanError? {
        guard var j = state.journey else { return .notStarted }
        guard state.kin.contains(where: { $0.id == kinID }) else { return .notOwned }
        if !on { j.caravan.removeAll { $0 == kinID }; state.journey = j; return nil }
        guard state.buddyID != kinID else { return .isBuddy }
        if j.caravan.contains(kinID) { return nil }
        guard j.caravan.count < rules.maxCaravan else { return .full }
        j.caravan.append(kinID)
        state.journey = j
        return nil
    }

    // MARK: Postcards

    /// Send a Wanderkin on a trip to a landmark you've reached: it brings home a postcard from there.
    public func sendToLandmark(_ kinID: UUID, length: TripLength, landmark: Int, rules: ExpeditionBalance = .init(),
                               state: inout GameState, now: Date) -> Result<Expedition, ExpeditionError> {
        guard landmarksReached(state).contains(where: { $0.id == landmark }) else { return .failure(.notOwned) }
        let result = sendOnExpedition(kinID, length: length, rules: rules, state: &state, now: now)
        if case .success(let trip) = result, let i = state.expeditions?.firstIndex(where: { $0.id == trip.id }) {
            state.expeditions?[i].destination = landmark
            return .success(state.expeditions![i])
        }
        return result
    }

    /// A returning trip to a landmark writes a postcard (called when a trip is collected).
    func notePostcard(_ trip: Expedition, state: inout GameState) {
        guard let dest = trip.destination, var j = state.journey,
              let kin = state.kin.first(where: { $0.id == trip.kinID }) else { return }
        j.postcards.append(Postcard(id: trip.id, landmark: dest, kinID: kin.id, species: kin.species,
                                    kinName: kin.name, sentAt: trip.startedAt))
        state.journey = j
    }

    /// Ancient blessings and sky events combine by taking the higher multiplier for each chance.
    func morphBoost(_ state: GameState, at now: Date) -> SkyBoost {
        let sky = live?.skyBoost(at: now) ?? .none
        guard isBlessed(state, now: now) else { return sky }
        let b = Kinlands.blessingBoost
        return SkyBoost(shadow: max(sky.shadow, b.shadow), cloud: max(sky.cloud, b.cloud), starlit: max(sky.starlit, b.starlit))
    }
}

/// Words a postcard says (written fresh each time it's shown, the same for the same card).
public enum PostcardWriter {
    public static func text(_ card: Postcard, speciesName: (String) -> String) -> String {
        guard let l = Kinlands.landmarks.first(where: { $0.id == card.landmark }),
              let r = Kinlands.region(l.regionID) else { return "Wish you were here!" }
        let who = card.kinName ?? speciesName(card.species)
        var rng = SeededRandom(seed: DiaryWriter.seed(card.id.uuidString))
        let openers = ["Made it to \(l.name)!", "Greetings from \(l.name), \(r.name)!", "I'm at \(l.name)!"]
        let middles = [l.lore, "\(r.blurb) I think I like it here.",
                       r.homeAnimals.contains(card.species) ? "Everyone here looks a bit like me. I feel at home." : "I met some locals. They were very friendly."]
        let ends = ["Bringing you something back. Love, \(who)", "Wish you were here. \(who)", "See you soon! \(who)"]
        return [openers.pick(&rng), middles.pick(&rng), ends.pick(&rng)].joined(separator: " ")
    }
}
