import Foundation

/// Elders (design doc): four Grown Wanderkin of the same species merge into one Elder; morphs carry through.
///
/// Assumed details (flagged in the doc's prototype table):
/// - You pick one of the four as the keeper. It becomes the Elder and keeps its name, morph, parents and
///   history; the other three are used up. Their steps together are added to the Elder's.
/// - If a First Kin is among the four, it must be the keeper (the badge is permanent).
/// - None of the four can be out on a trip or looking after a pairing egg.
extension GameEngine {
    public enum ElderError: Error, Equatable {
        case needFour, notOwned, mixedSpecies, notGrown, busy, firstKinMustBeKeeper, alreadyElder
    }

    /// Grown (not Elder) Wanderkin free to merge, grouped by species, only species with at least four.
    public func elderCandidates(_ state: GameState) -> [String: [Wanderkin]] {
        let busy = busyParents(state).union(awayKin(state))
        let ready = state.kin.filter { $0.stage(balance) == .grown && !busy.contains($0.id) }
        return Dictionary(grouping: ready, by: \.species).filter { $0.value.count >= 4 }
    }

    @discardableResult
    public func mergeIntoElder(keeper: UUID, others: [UUID], state: inout GameState) -> Result<Wanderkin, ElderError> {
        let ids = [keeper] + others
        guard Set(ids).count == 4 else { return .failure(.needFour) }
        let group = ids.compactMap { id in state.kin.first { $0.id == id } }
        guard group.count == 4 else { return .failure(.notOwned) }
        guard Set(group.map(\.species)).count == 1 else { return .failure(.mixedSpecies) }
        guard !group.contains(where: { $0.isElder == true }) else { return .failure(.alreadyElder) }
        guard group.allSatisfy({ $0.stage(balance) == .grown }) else { return .failure(.notGrown) }
        let busy = busyParents(state).union(awayKin(state))
        guard !ids.contains(where: busy.contains) else { return .failure(.busy) }
        if group.dropFirst().contains(where: \.isFirstKin) { return .failure(.firstKinMustBeKeeper) }

        guard let k = state.kin.firstIndex(where: { $0.id == keeper }) else { return .failure(.notOwned) }
        state.kin[k].isElder = true
        state.kin[k].stepsTogether += group.dropFirst().reduce(0) { $0 + $1.stepsTogether }
        let elder = state.kin[k]
        state.kin.removeAll { others.contains($0.id) }
        if let buddy = state.buddyID, others.contains(buddy) { state.buddyID = keeper }
        return .success(elder)
    }
}
