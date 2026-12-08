import Foundation
import XCTest
@testable import WanderkinCore

final class FriendTests: XCTestCase {
    func testCodesValidateAndCatchTypos() {
        var rng = SeededRandom(seed: 2)
        for _ in 0..<200 {
            let c = FriendCode.generate(using: &rng)
            XCTAssertEqual(c.count, 9)
            XCTAssertEqual(FriendCode.normalize(c), c)
            XCTAssertEqual(FriendCode.normalize(c.lowercased().replacingOccurrences(of: "-", with: " ")), c)
            // Change one character: the check character notices.
            var chars = Array(c)
            chars[1] = chars[1] == "A" ? "B" : "A"
            XCTAssertNil(FriendCode.normalize(String(chars)))
        }
        XCTAssertNil(FriendCode.normalize("hello"))
    }

    func testLinkRoundTrip() {
        var rng = SeededRandom(seed: 4)
        let c = FriendCode.generate(using: &rng)
        XCTAssertEqual(FriendCode.code(from: FriendCode.link(c)), c)
        XCTAssertNil(FriendCode.code(from: URL(string: "https://example.com/friend/\(c)")!))
    }

    func testAddingFriends() {
        let engine = GameEngine()
        var state = GameState(createdAt: Date())
        let mine = engine.myFriendCode(state: &state)
        XCTAssertEqual(engine.myFriendCode(state: &state), mine, "stays the same")
        XCTAssertEqual(engine.addFriend(code: mine, state: &state, now: Date()).failure, .ownCode)
        XCTAssertEqual(engine.addFriend(code: "nope", state: &state, now: Date()).failure, .invalidCode)
        var rng = SeededRandom(seed: 9)
        let other = FriendCode.generate(using: &rng)
        XCTAssertNotNil(try? engine.addFriend(code: other, state: &state, now: Date()).get())
        XCTAssertEqual(engine.addFriend(code: other, state: &state, now: Date()).failure, .alreadyFriends)
        engine.removeFriend(other, state: &state)
        XCTAssertEqual(state.friends?.count, 0)
    }
}
