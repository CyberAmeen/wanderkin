import Foundation

/// The Kinlands Journey (Dec 13 2026 grand ideas): map, Ancients, caravan, postcards, rumours.
/// Rules live in Core (Kinlands.swift, Legends.swift); these are the store actions the screens call.
extension GameStore {
    var journey: JourneyRecord? { state.journey }
    var journeyKm: Double { state.journey?.km ?? 0 }
    var currentRegion: KinlandsRegion { Kinlands.region(atKm: journeyKm) }
    var nextLandmark: Landmark? { engine.nextLandmark(state) }
    var stepsToNextLandmark: Int? { engine.stepsToNextLandmark(state) }
    var landmarksReached: [Landmark] { engine.landmarksReached(state) }
    var journeyFindsWaiting: Int { engine.journeyFindsWaiting(state) }
    var isBlessed: Bool { engine.isBlessed(state, now: Date()) }

    /// How far through the current region you are (0...1).
    var regionProgress: Double {
        let r = currentRegion
        return min(1, max(0, (journeyKm - Kinlands.startKm(of: r.id)) / r.lengthKm))
    }

    func setOutOnJourney() {
        var s = state
        engine.startJourney(state: &s, now: Date())
        replaceState(s)
        Feedback.play(.tripHome)
    }

    @discardableResult
    func collectJourneyFinds() -> JourneyFinds {
        var s = state
        let finds = engine.collectJourneyFinds(state: &s)
        guard finds.steps > 0 || !finds.treats.isEmpty else { return finds }
        engine.refreshPassport(state: &s)
        replaceState(s)
        Feedback.play(.tradeComplete)
        return finds
    }

    /// The oldest arrival or Ancient not yet shown on a title card.
    var nextTitleCard: String? { state.journey?.unseen.first }

    func markTitleCardSeen(_ id: String) {
        guard var j = state.journey else { return }
        j.unseen.removeAll { $0 == id }
        var s = state
        s.journey = j
        replaceState(s)
    }

    // MARK: Caravan

    func isInCaravan(_ id: UUID) -> Bool { state.journey?.caravan.contains(id) ?? false }

    /// Add or remove a Wanderkin from the caravan; returns a message if it can't.
    func setInCaravan(_ id: UUID, _ on: Bool) -> String? {
        var s = state
        switch engine.setInCaravan(id, on, state: &s) {
        case nil:
            replaceState(s)
            return nil
        case .full?: return "Your caravan is full (\(KinlandsBalance().maxCaravan) Wanderkin). Send someone home first."
        case .isBuddy?: return "Your walking buddy already leads the caravan."
        case .notStarted?: return "Set out on the journey first."
        case .notOwned?: return "Pick one of your Wanderkin."
        }
    }

    // MARK: Postcards

    func sendToLandmark(_ kinID: UUID, length: TripLength, landmark: Int) -> String? {
        var s = state
        switch engine.sendToLandmark(kinID, length: length, landmark: landmark, rules: expeditionRules, state: &s, now: Date()) {
        case .success:
            replaceState(s)
            return nil
        case .failure(.isBuddy): return "Your walking buddy stays with you. Pick someone else."
        case .failure(.alreadyAway): return "They're already out exploring."
        case .failure(.tooManyTrips): return "Only \(expeditionRules.maxTrips) trips at a time."
        case .failure(.notOwned): return "You can only send them somewhere you've already been."
        }
    }

    var postcards: [Postcard] { (state.journey?.postcards ?? []).reversed() }

    func postcardText(_ card: Postcard) -> String {
        PostcardWriter.text(card) { CreatureLibrary.displayName(for: $0) }
    }

    // MARK: Rumours

    func heardRumour(_ id: String) -> Bool { state.journey?.rumours.contains(id) ?? false }
}
