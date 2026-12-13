import Foundation

// Legend Rumours (Dec 13 2026, "five grand ideas"): the 8 mythic recipes stay secret, but the Kinlands
// whisper about them. Each mythic has 3 rumours: two overheard at landmarks while crossing the region of
// the Ancient who remembers that legend, and the last told by the Ancient itself. Hearing all 3 makes the
// recipe readable in the Rumour Book. The recipe still has to be bred, so walking is the only way to learn it.
// FLAGGED for Amin: this softens "recipes are truly secret" (they become earnable after a long walk).

public enum Legends {
    public struct Rumour: Equatable, Identifiable {
        public var id: String          // "phoenix.1"
        public var legend: String      // mythic id
        public var part: Int           // 1...3
        public var text: String
    }

    /// The rumours, in the order of the Ancients along the journey.
    public static let rumours: [Rumour] = {
        let t: [(String, [String])] = [
            ("thunderbird", ["Thunder starts with a crow who dreamed so hard of being an eagle that it grew the talons.",
                             "The storm needs a second wing: an owl that flies on a bat's leather wings when the moon is out.",
                             "Old Shell speaks, slow as a season: \"Eaglecrow and Batowl, raised side by side. That is how a storm hatches.\""]),
            ("mothman", ["In Lanternrow they whisper that the moth-winged watcher begins with an owl on bat wings.",
                         "The other half is a cat dressed in a crow's black feathers, who never blinks.",
                         "The Lamplighter dims every lamp in town and says: \"Batowl and Crowcat. Then watch the dark.\""]),
            ("phoenix", ["Foresters say the firebird begins with a fox whose fur glows like embers and never goes out.",
                         "They also say a cat with an owl's face and an owl's ears keeps the other half of the secret.",
                         "Cinderstag lowers its burning antlers: \"Ember Fox and Owlcat. That is how fire learns to fly.\""]),
            ("griffin", ["The old songs say the griffin has a leopard's body and an eagle's head.",
                         "The songs also mention an owl-eared cat, perched in the very first verse.",
                         "Mossback opens one eye, older than the forest: \"Eaglepard and Owlcat. Wings and a lion's heart.\""]),
            ("ahuizotl", ["Marsh folk say the water-dog begins with a masked raccoon grown as big as a bear.",
                          "The rest of it swims: an otter that wears a raccoon's mask.",
                          "The Glowmother's frills ripple across the lake: \"Bearcoon and Racotter. Mind your fingers.\""]),
            ("nessie", ["Sailors say the long-necked one starts with an axolotl carrying a turtle's shell.",
                        "Its other half is an otter in a raccoon's mask, the same one the marsh folk talk about.",
                        "Skyhull sings from high above the waves: \"Shellotl and Racotter. Then go and find a deep lake.\""]),
            ("kitsune", ["Mountain shrines say the nine-tailed fox is half fire: a fox whose fur glows like embers.",
                         "The other half is snow: a fox dappled like the leopards of the high peaks.",
                         "The White Watcher's tail of snow settles around you: \"Ember Fox and Snowfox. Count the tails.\""]),
            ("dragon", ["In the scrub they say dragons begin in water, with an axolotl on leathery bat wings.",
                        "The other half is armour: a hedgehog that grew a pangolin's scales instead of spines.",
                        "Dunescale lifts its mesa-plated head: \"Batlotl and Scalehog. Every dragon starts small.\""]),
        ]
        var out: [Rumour] = []
        for pair in t {
            for (k, line) in pair.1.enumerated() {
                out.append(Rumour(id: "\(pair.0).\(k + 1)", legend: pair.0, part: k + 1, text: line))
            }
        }
        return out
    }()

    public static func rumour(_ id: String) -> Rumour? { rumours.first { $0.id == id } }

    /// Rumour heard on reaching a landmark, if any: parts 1 and 2 of the legend whose Ancient ends that
    /// region, a third and two thirds of the way through the region's landmarks.
    public static func rumourAt(landmark id: Int) -> String? { placements[id] }

    static let placements: [Int: String] = {
        var out: [Int: String] = [:]
        for r in Kinlands.regions {
            let ids = Kinlands.landmarks.filter { $0.regionID == r.id }.map(\.id)
            guard ids.count >= 3 else { continue }
            out[ids[ids.count / 3]] = "\(r.ancient.legend).1"
            out[ids[(ids.count * 2) / 3]] = "\(r.ancient.legend).2"
        }
        return out
    }()

    /// Landmark where a rumour is told (nil for the Ancients' parts).
    public static func landmark(for rumourID: String) -> Int? { placements.first { $0.value == rumourID }?.key }

    /// How many parts of a legend you've heard.
    public static func heard(_ legend: String, in state: GameState) -> Int {
        (state.journey?.rumours ?? []).filter { $0.hasPrefix(legend + ".") }.count
    }
}
