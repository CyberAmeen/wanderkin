import Foundation

/// The rules of the step loop. Pure logic: give it the state, steps and the time,
/// get back the new state and what happened. No phone APIs, so it's fully unit tested.
public struct GameEngine {
    public var balance: GameBalance
    public var calendar: Calendar
    /// Live events from the server (egg rotations...). nil = no events.
    public var live: LiveConfig?
    /// Real-world coats rolled at hatch. nil = no coats.
    public var coats: CoatCatalog?
    /// Species catalog, for rules that need to know a hybrid's parents (hybrid coats).
    public var catalog: SpeciesCatalog?

    public init(balance: GameBalance = .standard, calendar: Calendar = .current, live: LiveConfig? = nil,
                coats: CoatCatalog? = nil, catalog: SpeciesCatalog? = nil) {
        self.balance = balance
        self.calendar = calendar
        self.live = live
        self.coats = coats
        self.catalog = catalog
    }

    /// The three starter-nest eggs to choose from (shown before the player has any egg).
    public func starterChoices() -> [Egg.Kind] { (0..<3).map { .starter(pattern: $0) } }

    /// The player picks one starter egg. Steps count from this moment on: a new player starts at 0
    /// (Amin, Dec 8 2026; replaces the old "steps already walked today count" rule).
    @discardableResult
    public func pickStarter(pattern: Int, state: inout GameState, now: Date) -> Egg? {
        guard !state.hasPickedStarter else { return nil }
        let egg = Egg(kind: .starter(pattern: pattern), stepsRequired: balance.starterEggSteps, receivedAt: now)
        state.eggs.append(egg)
        state.hasPickedStarter = true
        state.stepsCountedThrough = now
        return egg
    }

    /// Add steps walked since the last sync. Feeds every egg and the walking buddy,
    /// then hatches eggs that are ready and hands out the gift egg when it's due.
    /// `partySize`: how many Wanderers walked these steps together (1 = alone). The party bonus adds to
    /// spendable steps and expedition progress only, never to eggs or growth.
    public func addSteps<R: RandomNumberGenerator>(_ steps: Int, through time: Date, partySize: Int = 1,
                                                   state: inout GameState, rng: inout R) -> [GameEvent] {
        var events: [GameEvent] = []
        let n = min(max(0, steps), balance.maxStepsPerSync)
        let countedFrom = state.stepsCountedThrough
        let discoveredBefore = state.discoveredSpecies
        if let last = state.stepsCountedThrough, time > last { state.stepsCountedThrough = time }
        state.totalSteps += n
        let bonus = partyBonus(for: n, partySize: partySize, state: &state, now: time)
        state.wallet = (state.wallet ?? 0) + n + bonus

        for i in state.eggs.indices {
            if case let (a, b)? = state.eggs[i].parents, let buddy = state.buddyID, buddy == a || buddy == b {
                state.eggs[i].steps += n * balance.parentWalkMultiplier
                state.eggs[i].stepsWithParent?[buddy, default: 0] += n
            } else {
                state.eggs[i].steps += n
            }
        }

        if let id = state.buddyID, let i = state.kin.firstIndex(where: { $0.id == id }) {
            let before = state.kin[i].stage(balance)
            state.kin[i].stepsTogether += n
            state.stepsWithSpecies?[state.kin[i].species, default: 0] += n
            if state.stepsWithSpecies == nil { state.stepsWithSpecies = [state.kin[i].species: n] }
            let after = state.kin[i].stage(balance)
            if after > before { events.append(.grewUp(kinID: id, stage: after)) }
        }

        events += advanceExpeditions(n, bonus: bonus, state: &state)
        advanceJourney(n, state: &state, now: time)   // walked steps only: before hatching, so a fresh blessing counts
        events += hatchReadyEggs(state: &state, now: time, rng: &rng)
        events += advanceWelcomeTrail(state: &state, now: time)
        events += grantGiftEggIfDue(state: &state, now: time)
        recordWalk(n, from: countedFrom, to: time, state: &state)
        noteGrowth(events, state: &state)
        let stamps = refreshPassport(state: &state)
        if n > 0 || !events.isEmpty || !stamps.isEmpty {
            recordDiary(events: events, newStamps: stamps, discoveredBefore: discoveredBefore, state: &state, now: time)
        }
        return events
    }

    /// Extra steps a walking party earns for `n` walked steps, using up today's party allowance.
    func partyBonus(for n: Int, partySize: Int, state: inout GameState, now: Date) -> Int {
        let m = balance.partyMultiplier(partySize)
        guard m > 1, n > 0 else { return 0 }
        let today = calendar.startOfDay(for: now)
        if state.partyBonusDay.map({ calendar.startOfDay(for: $0) }) != today {
            state.partyBonusDay = today
            state.partyStepsToday = 0
        }
        let eligible = min(n, max(0, balance.partyDailyCap - (state.partyStepsToday ?? 0)))
        state.partyStepsToday = (state.partyStepsToday ?? 0) + eligible
        return Int((Double(eligible) * (m - 1)).rounded())
    }

    /// Which base animal gives a hybrid its body (nil for non-hybrids). 
    public func hybridBody(_ id: String) -> String? {
        if case let .hybrid(_, body)? = catalog?.info(id)?.kind { return body }
        return nil
    }

    /// Hatch every egg that has enough steps. The first ever hatch gets the First Kin badge
    /// and becomes the walking buddy.
    public func hatchReadyEggs<R: RandomNumberGenerator>(state: inout GameState, now: Date,
                                                         rng: inout R) -> [GameEvent] {
        var events: [GameEvent] = []
        let sky = morphBoost(state, at: now)
        for egg in state.eggs where egg.isReady {
            var kin: Wanderkin
            if let species = egg.leadingResult, case let (a, b)? = egg.parents {
                kin = Wanderkin(species: species, hatchedAt: now, isFirstKin: state.kin.isEmpty, fromEgg: egg.kind)
                kin.parentIDs = [a, b]
                let parents = [a, b].compactMap { id in state.kin.first { $0.id == id } }
                kin.parentSpecies = parents.map(\.species)
                let traits = parents.map(\.morphTrait)
                // Walking with either parent species raises the odds.
                let walked = parents.map { state.stepsWithSpecies?[$0.species] ?? 0 }.max() ?? 0
                kin.apply(MorphRules.inherit(traits.first ?? MorphTrait(), traits.last ?? MorphTrait(),
                                             stepsWithSpecies: walked, odds: balance.morphOdds, sky: sky, rng: &rng))
            } else {
                // Starter eggs are always the commons; gift eggs follow a live event's egg rotation.
                let pool = egg.kind == .gift ? (live?.hatchPool(at: now, default: balance.commonSpecies) ?? balance.commonSpecies)
                                             : balance.commonSpecies
                let species = pool.randomElement(using: &rng) ?? "fox"
                kin = Wanderkin(species: species, hatchedAt: now, isFirstKin: state.kin.isEmpty, fromEgg: egg.kind)
                kin.apply(MorphRules.roll(stepsWithSpecies: state.stepsWithSpecies?[species] ?? 0,
                                          odds: balance.morphOdds, sky: sky, rng: &rng))
            }
            if kin.parentIDs == nil {
                // Base animals roll a real-world coat.
                kin.coat = coats?.roll(species: kin.species, rng: &rng)
            } else if let body = kin.parentSpecies?.first(where: { p in
                         // The body parent: the hybrid's name ends in its shape (catalog knows which).
                         hybridBody(kin.species) == p }),
                      let parent = kin.parentIDs?.compactMap({ id in state.kin.first { $0.id == id } }).first(where: { $0.species == body }) {
                // Hybrids inherit the body parent's actual coat (art: Creatures/<hybrid>/coats/<body>_<coat>).
                kin.coat = CoatCatalog.hybridCoat(bodySpecies: body, bodyParentCoat: parent.coat)
            }
            kin.personality = rollPersonality(for: kin, state: state)
            state.kin.append(kin)
            state.markDiscovered(kin.species)
            if state.buddyID == nil { state.buddyID = kin.id }
            events.append(.eggHatched(eggID: egg.id, kinID: kin.id))
        }
        state.eggs.removeAll { $0.isReady }
        return events
    }

    /// Day two: a returning player with their first Wanderkin gets a gift egg.
    public func grantGiftEggIfDue(state: inout GameState, now: Date) -> [GameEvent] {
        guard !state.giftEggGranted, !state.kin.isEmpty, state.hasPickedStarter else { return [] }
        let firstDay = calendar.startOfDay(for: state.createdAt)
        guard calendar.startOfDay(for: now) > firstDay else { return [] }
        let egg = Egg(kind: .gift, stepsRequired: balance.giftEggSteps, receivedAt: now)
        state.eggs.append(egg)
        state.giftEggGranted = true
        return [.giftEggArrived(eggID: egg.id)]
    }

    public enum PairingError: Error, Equatable {
        case notOwned, alreadyPairing, away, notAllowed(String)
    }

    /// Animals currently tied up in an unhatched pairing egg.
    public func busyParents(_ state: GameState) -> Set<UUID> {
        Set(state.eggs.compactMap(\.parents).flatMap { [$0.0, $0.1] })
    }

    /// Pair two Wanderkin you own into an egg. Parents are not used up; each can be in one pairing at a time.
    public func startPairing(_ a: UUID, _ b: UUID, catalog: SpeciesCatalog, state: inout GameState,
                             now: Date) -> Result<Egg, PairingError> {
        guard a != b, let ka = state.kin.first(where: { $0.id == a }),
              let kb = state.kin.first(where: { $0.id == b }) else { return .failure(.notOwned) }
        let busy = busyParents(state)
        if busy.contains(a) || busy.contains(b) { return .failure(.alreadyPairing) }
        let away = awayKin(state)
        if away.contains(a) || away.contains(b) { return .failure(.away) }
        let ifA: SpeciesInfo, ifB: SpeciesInfo
        switch catalog.pairingOutcome(ka.species, kb.species) {
        case let .hybrid(x, y): (ifA, ifB) = (x, y)
        case let .mythic(m): (ifA, ifB) = (m, m)
        case let .notAllowed(reason): return .failure(.notAllowed(reason))
        }
        var egg = Egg(kind: .pairing(parentA: a, parentB: b, ifALeads: ifA.id, ifBLeads: ifB.id),
                      stepsRequired: balance.pairingEggSteps(max(ifA.rarity, ifB.rarity)), receivedAt: now)
        egg.stepsWithParent = [a: 0, b: 0]
        state.eggs.append(egg)
        return .success(egg)
    }

    public func name(_ kinID: UUID, _ name: String, state: inout GameState) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let i = state.kin.firstIndex(where: { $0.id == kinID }) else { return }
        state.kin[i].name = trimmed.isEmpty ? nil : String(trimmed.prefix(20))
    }

    /// Developer/testing: add any animal straight to the collection.
    @discardableResult
    public func devGive(_ species: String, morph: Morph? = nil, carried: Carried? = nil,
                        state: inout GameState, now: Date) -> Wanderkin {
        var kin = Wanderkin(species: species, hatchedAt: now, isFirstKin: state.kin.isEmpty, fromEgg: .gift)
        kin.morph = morph
        kin.carried = carried
        var rng = SystemRandomNumberGenerator()
        kin.coat = coats?.roll(species: species, rng: &rng)
        if morph == .starlit { kin.starSeed = UInt64.random(in: 1...UInt64.max) }
        kin.personality = rollPersonality(for: kin, state: state)
        state.kin.append(kin)
        state.markDiscovered(kin.species)
        if state.buddyID == nil { state.buddyID = kin.id }
        return kin
    }

    public func setBuddy(_ kinID: UUID, state: inout GameState) {
        if state.kin.contains(where: { $0.id == kinID }), !awayKin(state).contains(kinID) { state.buddyID = kinID }
    }
}

/// Small deterministic random generator, for tests and reproducible hatches.
public struct SeededRandom: RandomNumberGenerator {
    private var x: UInt64
    public init(seed: UInt64) { x = seed }
    public mutating func next() -> UInt64 {
        x &+= 0x9E37_79B9_7F4A_7C15
        var z = x
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
