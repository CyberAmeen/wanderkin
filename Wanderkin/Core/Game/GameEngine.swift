import Foundation

/// The rules of the step loop. Pure logic: give it the state, steps and the time,
/// get back the new state and what happened. No phone APIs, so it's fully unit tested.
public struct GameEngine {
    public var balance: GameBalance
    public var calendar: Calendar

    public init(balance: GameBalance = .standard, calendar: Calendar = .current) {
        self.balance = balance
        self.calendar = calendar
    }

    /// The three starter-nest eggs to choose from (shown before the player has any egg).
    public func starterChoices() -> [Egg.Kind] { (0..<3).map { .starter(pattern: $0) } }

    /// The player picks one starter egg. Steps already walked today will count toward it.
    @discardableResult
    public func pickStarter(pattern: Int, state: inout GameState, now: Date) -> Egg? {
        guard !state.hasPickedStarter else { return nil }
        let egg = Egg(kind: .starter(pattern: pattern), stepsRequired: balance.starterEggSteps, receivedAt: now)
        state.eggs.append(egg)
        state.hasPickedStarter = true
        state.stepsCountedThrough = calendar.startOfDay(for: now)
        return egg
    }

    /// Add steps walked since the last sync. Feeds every egg and the walking buddy,
    /// then hatches eggs that are ready and hands out the gift egg when it's due.
    public func addSteps<R: RandomNumberGenerator>(_ steps: Int, through time: Date, state: inout GameState,
                                                   rng: inout R) -> [GameEvent] {
        var events: [GameEvent] = []
        let n = min(max(0, steps), balance.maxStepsPerSync)
        if let last = state.stepsCountedThrough, time > last { state.stepsCountedThrough = time }
        state.totalSteps += n

        for i in state.eggs.indices { state.eggs[i].steps += n }

        if let id = state.buddyID, let i = state.kin.firstIndex(where: { $0.id == id }) {
            let before = state.kin[i].stage(balance)
            state.kin[i].stepsTogether += n
            let after = state.kin[i].stage(balance)
            if after > before { events.append(.grewUp(kinID: id, stage: after)) }
        }

        events += hatchReadyEggs(state: &state, now: time, rng: &rng)
        events += grantGiftEggIfDue(state: &state, now: time)
        return events
    }

    /// Hatch every egg that has enough steps. The first ever hatch gets the First Kin badge
    /// and becomes the walking buddy.
    public func hatchReadyEggs<R: RandomNumberGenerator>(state: inout GameState, now: Date,
                                                         rng: inout R) -> [GameEvent] {
        var events: [GameEvent] = []
        for egg in state.eggs where egg.isReady {
            let species = balance.commonSpecies.randomElement(using: &rng) ?? "fox"
            let kin = Wanderkin(species: species, hatchedAt: now, isFirstKin: state.kin.isEmpty, fromEgg: egg.kind)
            state.kin.append(kin)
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

    public func name(_ kinID: UUID, _ name: String, state: inout GameState) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let i = state.kin.firstIndex(where: { $0.id == kinID }) else { return }
        state.kin[i].name = trimmed.isEmpty ? nil : String(trimmed.prefix(20))
    }

    public func setBuddy(_ kinID: UUID, state: inout GameState) {
        if state.kin.contains(where: { $0.id == kinID }) { state.buddyID = kinID }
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
