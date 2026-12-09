import Foundation

extension GameEngine {
    /// Fix a save that got into an impossible state (an animal traded or merged away while it was on a trip,
    /// a buddy that no longer exists, duplicate ids from an interrupted trade). Run on every load.
    /// Returns a short note per fix (for logs), empty when the save was fine.
    @discardableResult
    public func repair(_ state: inout GameState) -> [String] {
        var notes: [String] = []
        var seen = Set<UUID>()
        let before = state.kin.count
        state.kin = state.kin.filter { seen.insert($0.id).inserted }
        if state.kin.count != before { notes.append("removed \(before - state.kin.count) duplicate animals") }

        let ids = Set(state.kin.map(\.id))
        if let trips = state.expeditions {
            let kept = trips.filter { ids.contains($0.kinID) }
            if kept.count != trips.count {
                notes.append("ended \(trips.count - kept.count) trips whose traveller is gone")
                state.expeditions = kept
            }
        }
        if let buddy = state.buddyID, !ids.contains(buddy) {
            state.buddyID = state.kin.first(where: { k in !(state.expeditions ?? []).contains { $0.kinID == k.id } })?.id
            notes.append("picked a new walking buddy")
        }
        let owned = Set(state.kin.map(\.species))
        let known = Set(state.discovered ?? [])
        if !owned.isSubset(of: known) {
            state.discovered = (state.discovered ?? []) + owned.subtracting(known).sorted()
            notes.append("added owned animals to the book")
        }
        if let w = state.wallet, w < 0 { state.wallet = 0; notes.append("reset a negative wallet") }
        return notes
    }
}
