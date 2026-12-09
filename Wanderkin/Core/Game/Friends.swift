import Foundation

/// Friend codes (design doc "Friend codes and walking together"): add friends by code or QR, no free-text chat.
/// A code looks like "WK7Q-4MZP": 7 random characters plus a check character that catches typos.
/// The alphabet leaves out look-alikes (0/O, 1/I/L). The server will guarantee codes are unique.
public enum FriendCode {
    static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")

    public static func generate<R: RandomNumberGenerator>(using rng: inout R) -> String {
        let body = (0..<7).map { _ in alphabet.randomElement(using: &rng)! }
        return format(body + [check(body)])
    }

    /// Uppercases, drops spaces and dashes, and fixes common look-alikes. nil if it isn't a valid code.
    public static func normalize(_ input: String) -> String? {
        let map: [Character: Character] = ["0": "Q", "O": "Q", "1": "J", "I": "J", "L": "J"]
        let chars = input.uppercased().filter { !" -".contains($0) }.map { map[$0] ?? $0 }
        guard chars.count == 8, chars.allSatisfy(alphabet.contains) else { return nil }
        guard check(Array(chars.prefix(7))) == chars[7] else { return nil }
        return format(chars)
    }

    /// Link for the QR code; the phone's camera opens the app with it.
    public static func link(_ code: String) -> URL { URL(string: "wanderkin://friend/\(code)")! }

    public static func code(from url: URL) -> String? {
        guard url.scheme == "wanderkin", url.host == "friend" else { return nil }
        return normalize(url.lastPathComponent)
    }

    private static func check(_ body: [Character]) -> Character {
        let sum = body.enumerated().reduce(0) { $0 + ($1.offset + 1) * (alphabet.firstIndex(of: $1.element) ?? 0) }
        return alphabet[sum % alphabet.count]
    }

    private static func format(_ c: [Character]) -> String { String(c.prefix(4)) + "-" + String(c.suffix(4)) }
}

public struct Friend: Codable, Equatable, Identifiable {
    public var id: String { code }
    public var code: String
    /// Shown name (from the server once online; until then "Wanderer WK7Q").
    public var name: String
    public var addedAt: Date
    /// Their server id once the friendship is made on the server (nil = only on this phone so far).
    public var uid: String?

    public init(code: String, name: String, addedAt: Date, uid: String? = nil) {
        self.code = code
        self.name = name
        self.addedAt = addedAt
        self.uid = uid
    }

    /// Server friends first, then ones still only on this phone (not yet sent, or code not found).
    public static func merge(server: [Friend], local: [Friend]) -> [Friend] {
        let known = Set(server.map(\.code))
        return server + local.filter { $0.uid == nil && !known.contains($0.code) }
    }
}

extension GameEngine {
    public enum FriendError: Error, Equatable { case invalidCode, ownCode, alreadyFriends, tooMany }
    public static let maxFriends = 100

    /// This player's own code, made once and kept.
    public func myFriendCode(state: inout GameState) -> String {
        if let c = state.friendCode { return c }
        var rng = SystemRandomNumberGenerator()
        let c = FriendCode.generate(using: &rng)
        state.friendCode = c
        return c
    }

    public func addFriend(code input: String, state: inout GameState, now: Date) -> Result<Friend, FriendError> {
        guard let code = FriendCode.normalize(input) else { return .failure(.invalidCode) }
        if code == state.friendCode { return .failure(.ownCode) }
        var list = state.friends ?? []
        if list.contains(where: { $0.code == code }) { return .failure(.alreadyFriends) }
        if list.count >= Self.maxFriends { return .failure(.tooMany) }
        let f = Friend(code: code, name: "Wanderer \(code.prefix(4))", addedAt: now)
        list.append(f)
        state.friends = list
        return .success(f)
    }

    public func removeFriend(_ code: String, state: inout GameState) {
        state.friends?.removeAll { $0.code == code }
    }
}
