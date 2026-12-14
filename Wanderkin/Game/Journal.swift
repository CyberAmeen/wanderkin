import Foundation

/// The Journal (Dec 13 2026 ideas): Buddy Diary, Wanderer Passport, Field Notes, Kin Families and Berry Rain.
/// Rules live in Core; these are the store actions the screens call.
extension GameStore {
    // MARK: Diary

    /// Diary pages, newest first.
    var diaryPages: [DiaryPage] {
        let writer = DiaryWriter { CreatureLibrary.displayName(for: $0) }
        let log = state.walkLog ?? WalkLog()
        return (state.diary ?? []).reversed().map { day in
            let temperament = state.kin.first { $0.id == day.buddyID }?.personality?.temperament
            return writer.page(for: day, walk: log.day(day.id), temperament: temperament)
        }
    }

    /// Today's page (once anything happened today).
    var todaysDiaryPage: DiaryPage? {
        diaryPages.first { $0.dayKey == DayKey.of(Date()) }
    }

    // MARK: Passport

    var wornTitle: String? { engine.wornTitle(state) }
    var unseenStamps: [String] { state.passport?.unseen ?? [] }
    var stampRewardsWaiting: Int { engine.unclaimedStampRewards(state) }

    func hasStamp(_ id: String) -> Bool { engine.hasStamp(id, state: state) }

    @discardableResult
    func claimStampRewards() -> Int {
        var s = state
        let paid = engine.claimStampRewards(state: &s)
        guard paid > 0 else { return 0 }
        replaceState(s)
        Feedback.play(.rarityReveal)
        return paid
    }

    func wearTitle(_ stampID: String?) {
        var s = state
        engine.wearTitle(stampID, state: &s)
        replaceState(s)
    }

    func markStampsSeen() {
        guard !unseenStamps.isEmpty else { return }
        var s = state
        engine.markStampsSeen(state: &s)
        replaceState(s)
    }

    /// Re-check stamps now (after a trade, an Elder, a Berry Rain round), not only at the next step sync.
    func refreshStamps() {
        var s = state
        if !engine.refreshPassport(state: &s).isEmpty { replaceState(s) }
    }

    // MARK: Field Notes

    func fieldNotes(_ species: String) -> FieldNotesProgress {
        let rarity = CreatureLibrary.catalog.info(species)?.rarity ?? .common
        return engine.fieldNotes(species, rarity: rarity, state: state)
    }

    /// Discovered species with every note filled but not yet claimed.
    var fieldNotesReady: [String] {
        state.discoveredSpecies.sorted().filter { fieldNotes($0).canClaim }
    }

    @discardableResult
    func claimFieldNotes(_ species: String) -> Int? {
        var s = state
        let rarity = CreatureLibrary.catalog.info(species)?.rarity ?? .common
        guard let paid = engine.claimFieldNotes(species, rarity: rarity, state: &s) else { return nil }
        engine.refreshPassport(state: &s)
        replaceState(s)
        Feedback.play(.rarityReveal)
        return paid
    }

    // MARK: Kin Families

    static let kinSets: [KinSet] = CreatureLibrary.catalog.kinSets()

    var setProgress: [SetProgress] { Self.kinSets.map { engine.setProgress($0, state: state) } }

    @discardableResult
    func claimSet(_ set: KinSet) -> Int {
        var s = state
        let paid = engine.claimSet(set, state: &s)
        guard paid > 0 else { return 0 }
        engine.refreshPassport(state: &s)
        replaceState(s)
        Feedback.play(.rarityReveal)
        return paid
    }

    // MARK: Berry Rain

    var berryRoundSeconds: Int { BerryRainBalance().roundSeconds(stepsToday: stepsToday) }
    var berryRoundsLeft: Int { engine.berryRoundsLeft(state: state, now: Date()) }
    var berryBest: Int { state.passport?.berryBest ?? 0 }

    func finishBerryRain(_ score: BerryRainScore) -> BerryRainReward {
        var s = state
        let reward = engine.finishBerryRain(score, state: &s, now: Date())
        engine.refreshPassport(state: &s)
        replaceState(s)
        return reward
    }

    // MARK: Journal badge

    /// Things waiting in the Journal (rewards to claim, new stamps): the Home card shows a dot.
    var journalWaiting: Int {
        unseenStamps.count + (stampRewardsWaiting > 0 ? 1 : 0) + fieldNotesReady.count
            + setProgress.filter { !$0.unclaimed.isEmpty }.count
    }
}
