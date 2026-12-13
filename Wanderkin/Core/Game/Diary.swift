import Foundation

/// The Buddy Diary: every day your walking buddy writes one page about the day you had together,
/// in its own voice (a Grumpy cat and a Playful otter tell the same 6,000 steps very differently).
/// Pages are built from what really happened: steps, when you walked most, hatches, growing up, trips home
/// and stamps. They keep 30 days, read like a scrapbook and share as a card.
///
/// The save stores facts only (DiaryDay); the words are written fresh by DiaryWriter, so new lines and
/// languages can be added without touching saves.
public struct DiaryDay: Codable, Equatable, Identifiable {
    public struct Growth: Codable, Equatable {
        public var species: String
        public var name: String?
        public var stage: GrowthStage
    }

    /// Day key (yyyy-MM-dd, local).
    public var id: String
    /// The buddy at the end of the day (who writes the page).
    public var buddyID: UUID?
    public var buddySpecies: String?
    public var buddyName: String?
    /// Species hatched today, and which of them were new to the Book.
    public var hatched: [String] = []
    public var discovered: [String] = []
    public var grew: [Growth] = []
    public var tripsHome = 0
    public var stamps: [String] = []

    public init(id: String) { self.id = id }
}

public enum DiaryRules {
    public static let keepDays = 30
}

extension GameEngine {
    /// Note today's happenings in the diary (called from `addSteps`, and when trips are collected).
    func recordDiary(events: [GameEvent], newStamps: [String], discoveredBefore: Set<String>,
                     state: inout GameState, now: Date) {
        let key = DayKey.of(now, calendar: calendar)
        var days = state.diary ?? []
        var day = days.last?.id == key ? days.removeLast() : DiaryDay(id: key)
        if let b = state.buddy {
            day.buddyID = b.id
            day.buddySpecies = b.species
            day.buddyName = b.name
        }
        for e in events {
            switch e {
            case let .eggHatched(_, kinID):
                if let k = state.kin.first(where: { $0.id == kinID }) {
                    day.hatched.append(k.species)
                    if !discoveredBefore.contains(k.species) && !day.discovered.contains(k.species) { day.discovered.append(k.species) }
                }
            case let .grewUp(kinID, stage):
                if let k = state.kin.first(where: { $0.id == kinID }) {
                    day.grew.append(.init(species: k.species, name: k.name, stage: stage))
                }
            case .expeditionReturned:
                day.tripsHome += 1
            case .giftEggArrived, .welcomeReward:
                break
            }
        }
        day.stamps += newStamps.filter { !day.stamps.contains($0) }
        days.append(day)
        if days.count > DiaryRules.keepDays { days.removeFirst(days.count - DiaryRules.keepDays) }
        state.diary = days
    }
}

/// One written page.
public struct DiaryPage: Equatable {
    public var dayKey: String
    public var author: String
    /// The paragraph lines, in order.
    public var lines: [String]
    public var signoff: String
    public var steps: Int
}

/// Writes diary pages. Deterministic: the same day always reads the same.
public struct DiaryWriter {
    /// Species id → display name ("owlcat" → "Owlcat").
    public var speciesName: (String) -> String

    public init(speciesName: @escaping (String) -> String) { self.speciesName = speciesName }

    public func page(for day: DiaryDay, walk: WalkLog.Day, temperament: Temperament?) -> DiaryPage {
        var rng = SeededRandom(seed: Self.seed(day.id + (day.buddyID?.uuidString ?? "")))
        let voice = Self.voices[temperament ?? .curious] ?? Self.voices[.curious]!
        let author = day.buddyName ?? day.buddySpecies.map(speciesName) ?? "Your buddy"
        var lines: [String] = []

        let steps = walk.steps
        let tier = steps == 0 ? 0 : steps < 3_000 ? 1 : steps < 10_000 ? 2 : 3
        lines.append(fill(voice.steps[tier].pick(&rng), steps: steps))

        if let peak = walk.peak, steps > 0 {
            lines.append(Self.peakLines[peak]!.pick(&rng))
        }
        for s in day.discovered.prefix(2) {
            lines.append(fill(Self.discoveryLines.pick(&rng), name: speciesName(s)))
        }
        let repeats = day.hatched.filter { !day.discovered.contains($0) }
        if let s = repeats.first {
            lines.append(fill(Self.hatchLines.pick(&rng), name: speciesName(s)) +
                         (repeats.count > 1 ? " And \(repeats.count - 1) more!" : ""))
        }
        for g in day.grew.prefix(2) {
            let who = g.species == day.buddySpecies && g.name == day.buddyName ? "I" : (g.name ?? speciesName(g.species))
            lines.append(who == "I" ? fill(Self.selfGrowLines.pick(&rng), stage: g.stage.title.lowercased())
                                    : fill(Self.growLines.pick(&rng), name: who, stage: g.stage.title.lowercased()))
        }
        if day.tripsHome > 0 {
            lines.append(day.tripsHome == 1 ? Self.tripLines.pick(&rng)
                                            : "\(day.tripsHome) friends came home from trips with their pockets full.")
        }
        for id in day.stamps.prefix(2) {
            if let s = Passport.stamp(id) { lines.append(fill(Self.stampLines.pick(&rng), name: s.title)) }
        }
        if lines.count < 3 { lines.append(voice.musings.pick(&rng)) }
        return DiaryPage(dayKey: day.id, author: author, lines: lines, signoff: voice.signoffs.pick(&rng), steps: steps)
    }

    private func fill(_ t: String, steps: Int = 0, name: String = "", stage: String = "") -> String {
        t.replacingOccurrences(of: "{steps}", with: steps.formatted())
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{stage}", with: stage)
    }

    /// FNV-1a, so a page reads the same on every launch (Swift's own hashing changes per launch).
    static func seed(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return h
    }

    struct Voice {
        /// Step lines for: no steps, a little, a good day, a huge day.
        var steps: [[String]]
        var musings: [String]
        var signoffs: [String]
    }

    static let voices: [Temperament: Voice] = [
        .playful: Voice(steps: [
            ["We didn't go anywhere today. I zoomed around the den eleven times instead."],
            ["{steps} steps! Short, but I chased a leaf for most of them."],
            ["{steps} steps of pure running. I would like to do it again. Right now."],
            ["{steps} STEPS!!! My legs are still bouncing. Best. Day. Ever."]],
            musings: ["I invented a game where you chase me. You should try it.", "The ball is hiding again. I'll find it."],
            signoffs: ["Again tomorrow?", "Race you!", "Zoom zoom,"]),
        .sleepy: Voice(steps: [
            ["A rest day. I napped. Then I napped about the nap."],
            ["{steps} steps. A good warm-up for a long nap."],
            ["{steps} steps. Very brave of us. I deserve the cushion."],
            ["{steps} steps... I'm writing this with my eyes closed."]],
            musings: ["The cushion was perfectly warm at 2 o'clock.", "I dreamed we walked to the moon."],
            signoffs: ["Yawn,", "Zzz,", "Goodnight,"]),
        .curious: Voice(steps: [
            ["No walk today, so I inspected every corner of the den. Twice."],
            ["{steps} steps. I counted most of them."],
            ["{steps} steps and I noticed at least forty new smells."],
            ["{steps} steps! Every one of them led somewhere I'd never been."]],
            musings: ["Question: where does the pond go at night?", "I found a pebble shaped exactly like an egg."],
            signoffs: ["More questions tomorrow,", "Curiously yours,", "Sniff sniff,"]),
        .shy: Voice(steps: [
            ["We stayed in today. I liked that. It was quiet."],
            ["{steps} steps. I stayed close to your feet the whole way."],
            ["{steps} steps. I only hid behind you twice."],
            ["{steps} steps... I was brave today. I think."]],
            musings: ["I peeked out from behind the tree and nobody saw. Good.", "I like it when it's just us."],
            signoffs: ["(quietly),", "See you soon,", "Thank you,"]),
        .bold: Voice(steps: [
            ["No walk today. I guarded the den. Nobody got past me."],
            ["{steps} steps. Easy. I could have led the way for ten times that."],
            ["{steps} steps. I led. Obviously."],
            ["{steps} steps. Legendary. Write it in the history books."]],
            musings: ["I stared down a butterfly today. It blinked first.", "Tomorrow I lead the walk."],
            signoffs: ["Onward,", "Fearlessly,", "Your champion,"]),
        .cuddly: Voice(steps: [
            ["We didn't walk, but we had lots of cuddles, and that counts."],
            ["{steps} steps side by side. My favourite kind of steps."],
            ["{steps} steps together. I leaned on you at every corner."],
            ["{steps} steps! I'm so proud of us. Group hug."]],
            musings: ["Everyone squeezed onto the cushion tonight.", "You smell like home."],
            signoffs: ["Hugs,", "Love,", "Snuggles,"]),
        .grumpy: Voice(steps: [
            ["No walk. Fine. I didn't want one anyway."],
            ["{steps} steps. Barely worth getting up for."],
            ["{steps} steps. My paws are tired. It was... okay."],
            ["{steps} steps. Absurd. I'm not impressed. (I'm a bit impressed.)"]],
            musings: ["Someone sat in my spot. I'm writing their name down.", "The sun was too sunny."],
            signoffs: ["Hmph,", "Whatever,", "Don't make it a habit,"]),
        .hungry: Voice(steps: [
            ["No walk today. More time for snacks, so it evens out."],
            ["{steps} steps. Enough to earn a berry, I'd say."],
            ["{steps} steps! That's at least three snacks' worth."],
            ["{steps} steps!! I'm starving. Is it dinner? It feels like dinner."]],
            musings: ["The honey jar looked at me. I looked back.", "I smelled something delicious near the bowl."],
            signoffs: ["Crumbs,", "Snack soon?", "Munch munch,"]),
        .showoff: Voice(steps: [
            ["No walk, so I practised my best poses for the den. Standing ovation."],
            ["{steps} steps. Everyone we passed was looking at me."],
            ["{steps} steps of looking fantastic."],
            ["{steps} steps! Someone should make a statue of us."]],
            musings: ["I did a spin and the whole den clapped. Probably.", "My good side is both sides."],
            signoffs: ["Autographs later,", "Stunningly,", "Ta-da!"]),
        .dreamy: Voice(steps: [
            ["A still day. I watched the clouds turn into other animals."],
            ["{steps} steps under a big sky."],
            ["{steps} steps. The world felt very wide today."],
            ["{steps} steps... I think we walked past the edge of the map."]],
            musings: ["I hummed to the moon. It hummed back, I'm sure of it.", "The stars were out early tonight."],
            signoffs: ["Dreamily,", "Under the stars,", "Hmm hmm,"]),
    ]

    static let peakLines: [WalkLog.PartOfDay: [String]] = [
        .earlyMorning: ["We were out before the sun was even up!", "The grass was still wet when we started."],
        .morning: ["Most of it was in the morning, when everything smells new.", "Morning walks are the best walks."],
        .afternoon: ["We did most of it in the afternoon sunshine.", "The afternoon was ours."],
        .evening: ["The best part was the evening, when the sky went orange.", "We walked into the sunset."],
        .night: ["We walked under the stars tonight.", "Night walks feel like a secret."],
    ]
    static let discoveryLines = ["A brand new {name} hatched today! Nobody in our den had ever seen one.",
                                 "Big news: a {name} hatched. That's a new page in the Book!"]
    static let hatchLines = ["Another {name} hatched. The den is getting crowded (in a good way).",
                             "A little {name} hatched and immediately fell asleep."]
    static let selfGrowLines = ["And I grew! I'm {stage} now. Look at me.", "I'm officially {stage}. I feel taller."]
    static let growLines = ["{name} grew up today and is {stage} now.", "{name} is {stage}! We had a little party."]
    static let tripLines = ["A friend came home from a trip with stories and treasure.",
                            "Someone got back from a trip and wouldn't stop talking about it."]
    static let stampLines = ["We earned the {name} stamp!", "New passport stamp: {name}."]
}

extension Array where Element == String {
    func pick(_ rng: inout SeededRandom) -> String {
        isEmpty ? "" : self[Int(rng.next() % UInt64(count))]
    }
}
