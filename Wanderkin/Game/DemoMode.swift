import Foundation

/// A fixed, good-looking game for App Store screenshots (Tools/screenshots.sh, .github/workflows/screenshots.yml).
/// Only active when the app is launched with `-WKDemo 1`, which nothing does outside the simulator script.
/// Launch arguments:
///   -WKDemo 1            use the demo game (saved to game-demo.json, never over the real save)
///   -WKTab home|trips|den|book
///   -WKNight 0|1         force the day (Storybook) or night (Night Atlas) look
///   -WKFlags kinWeb,skyEvents,firsts,migration   switch flagged features on
///   -WKScreen kinweb|card|elder|hatch   open one screen on top
///   -WKKin 3             which demo Wanderkin the card / hatch screen shows (index in the cast)
///   -WKHatchAuto 1       the hatch screen taps its own egg
enum DemoMode {
    static let defaults = UserDefaults.standard
    static var isOn: Bool { defaults.bool(forKey: "WKDemo") }
    static var tab: String? { isOn ? defaults.string(forKey: "WKTab") : nil }
    static var screen: String? { isOn ? defaults.string(forKey: "WKScreen") : nil }
    /// nil = follow the real clock.
    static var forcedNight: Bool? {
        guard isOn, defaults.object(forKey: "WKNight") != nil else { return nil }
        return defaults.bool(forKey: "WKNight")
    }
    /// The time of day the UI should show (forced in screenshot mode).
    static func timeOfDay(_ date: Date) -> TimeOfDay {
        forcedNight.map { $0 ? .night : .day } ?? TimeOfDay.at(date)
    }

    /// Screenshot mode, hatch screen: tap the egg by itself so the shot shows the reveal.
    static var hatchAuto: Bool { isOn && defaults.bool(forKey: "WKHatchAuto") }
    /// Screenshot mode: which demo Wanderkin (index in the cast) the hatch and card screens show.
    static var kinIndex: Int? { isOn && defaults.object(forKey: "WKKin") != nil ? defaults.integer(forKey: "WKKin") : nil }

    static var flags: [String] {
        guard isOn else { return [] }
        return (defaults.string(forKey: "WKFlags") ?? "").split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
    }

    /// A collection a few weeks in: a named buddy, hybrids, rare colours, a mythic, eggs warming, trips out.
    static func makeState(engine: GameEngine, now: Date = Date()) -> GameState {
        var state = GameState(createdAt: now.addingTimeInterval(-24 * 24 * 3600))
        _ = engine.pickStarter(pattern: 0, state: &state, now: state.createdAt)
        state.eggs.removeAll()
        let grown = engine.balance.grownAtSteps, young = engine.balance.youngAtSteps
        let cast: [(String, Morph?, String?, Int)] = [
            ("fox", nil, "Ember", grown + 4_200),
            ("owlcat", nil, "Hoot", grown),
            ("emberfox", nil, nil, young + 3_000),
            ("cat", .cloud, "Mochi", grown),
            ("raccoon", .shadow, "Bandit", young),
            ("redpanda", nil, nil, young + 1_000),
            ("phoenix", nil, "Solstice", young + 6_000),
            ("deerbun", nil, nil, 4_000),
            ("otter", nil, nil, grown),
            ("batowl", nil, nil, 2_000),
            ("axolotl", .starlit, "Nova", young),
            ("kitsune", nil, nil, 1_500),
        ]
        for (i, c) in cast.enumerated() {
            var k = engine.devGive(c.0, morph: c.1, state: &state, now: now.addingTimeInterval(Double(-i) * 86_400 * 2))
            k.name = c.2
            k.stepsTogether = c.3
            k.coat = nil   // the classic look, the same in every shot
            if c.1 == .starlit { k.starSeed = 0xC0FFEE; k.constellation = "Orion" }
            if let at = state.kin.firstIndex(where: { $0.id == k.id }) { state.kin[at] = k }
        }
        state.buddyID = state.kin.first?.id
        state.eggs = [
            Egg(kind: .gift, stepsRequired: 3_000, steps: 2_350, receivedAt: now.addingTimeInterval(-86_400)),
            Egg(kind: .starter(pattern: 1), stepsRequired: 5_000, steps: 1_200, receivedAt: now.addingTimeInterval(-3_600)),
        ]
        let away = state.kin.dropFirst(5).prefix(2).map(\.id)
        state.expeditions = zip(away, [(TripLength.medium, 0.6), (.long, 1.0)]).map { id, t in
            let need = ExpeditionBalance().steps(t.0)
            return Expedition(id: UUID(), kinID: id, length: t.0, stepsRequired: need, steps: Int(Double(need) * t.1),
                              startedAt: now.addingTimeInterval(-2 * 86_400), walkedSteps: Int(Double(need) * t.1))
        }
        state.decor = [("lantern", 0.18, 0.2), ("flower_patch", 0.72, 0.85), ("mushroom_ring", 0.35, 0.95), ("bench", 0.85, 0.3)]
            .map { PlacedDecor(id: UUID(), item: $0.0, x: $0.1, depth: $0.2) }
        state.welcomeClaimed = engine.balance.welcomeTrail.map(\.id)   // a few weeks in: the trail is done
        state.wallet = 4_280
        state.totalSteps = 186_400
        state.friendCode = "WK7Q-M3XA"
        state.friends = [Friend(code: "PL4N-T8RE", name: "Mossy Fern", addedAt: now), Friend(code: "B9QK-2HWD", name: "Sunny Acorn", addedAt: now)]
        state.discovered = Array(Set(state.kin.map(\.species) + ["rabbit", "squirrel", "crow", "owl", "bat", "deer", "foxcat",
                                                                   "catfox", "coonfox", "foxcoon", "cooncat", "catcoon", "snowfox"]))
        return state
    }
}
