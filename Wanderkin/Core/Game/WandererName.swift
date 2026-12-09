import Foundation

/// Wanderer names (Dec 9 2026): picked from two preset word lists, never typed, so every name is safe for kids.
/// The server checks names against the same lists (backend/functions/src/names.json; a test keeps them equal).
public enum WandererName {
    public static let adjectives = ["Sunny", "Mossy", "Misty", "Breezy", "Starry", "Cozy", "Brave", "Swift", "Gentle", "Lucky", "Golden", "Silver", "Amber", "Velvet", "Dusky", "Frosty", "Rosy", "Merry", "Quiet", "Bold", "Clever", "Curious", "Dreamy", "Fuzzy", "Happy", "Jolly", "Kind", "Little", "Mighty", "Nimble", "Plucky", "Rusty", "Snowy", "Sparkly", "Spry", "Sleepy", "Twinkly", "Wild", "Wise", "Zippy"]
    public static let nouns = ["Acorn", "Aspen", "Birch", "Bramble", "Brook", "Clover", "Comet", "Cedar", "Dune", "Ember", "Fern", "Firefly", "Glade", "Hazel", "Heather", "Juniper", "Lantern", "Maple", "Meadow", "Moss", "Nova", "Oak", "Pebble", "Pine", "Puddle", "Rain", "Ripple", "River", "Robin", "Sage", "Sky", "Sparrow", "Sprout", "Star", "Stone", "Summit", "Thistle", "Trail", "Willow", "Wren"]

    public static func make(_ adjective: String, _ noun: String) -> String? {
        guard adjectives.contains(adjective), nouns.contains(noun) else { return nil }
        return "\(adjective) \(noun)"
    }

    public static func random<R: RandomNumberGenerator>(using rng: inout R) -> (adjective: String, noun: String) {
        (adjectives.randomElement(using: &rng)!, nouns.randomElement(using: &rng)!)
    }

    /// Splits a saved name back into its two words (nil if it isn't a preset name).
    public static func parts(_ name: String) -> (adjective: String, noun: String)? {
        let w = name.split(separator: " ").map(String.init)
        guard w.count == 2, adjectives.contains(w[0]), nouns.contains(w[1]) else { return nil }
        return (w[0], w[1])
    }
}
