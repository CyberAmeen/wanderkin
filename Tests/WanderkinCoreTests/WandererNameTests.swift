import XCTest
@testable import WanderkinCore

final class WandererNameTests: XCTestCase {
    func testListsMatchTheServer() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("backend/functions/src/names.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        XCTAssertEqual(json?["adjectives"] as? [String], WandererName.adjectives)
        XCTAssertEqual(json?["nouns"] as? [String], WandererName.nouns)
    }

    func testOnlyPresetWordsMakeAName() {
        XCTAssertEqual(WandererName.make("Mossy", "Fern"), "Mossy Fern")
        XCTAssertNil(WandererName.make("Mossy", "Banana"))
        XCTAssertEqual(WandererName.parts("Brave Comet")?.noun, "Comet")
        XCTAssertNil(WandererName.parts("Wanderer WK7Q"))
    }
}
