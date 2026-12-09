import Foundation
import XCTest
@testable import WanderkinCore

final class KinWebTests: XCTestCase {
    let web = KinWeb(catalog: PairingTests.catalog)

    func testWholeRosterIsInTheSky() {
        let c = PairingTests.catalog
        XCTAssertEqual(web.stars.filter { $0.kind == .base }.count, 18)
        XCTAssertEqual(web.stars.filter { $0.kind == .hybrid }.count, c.hybridCount)
        XCTAssertEqual(web.stars.filter { $0.kind == .mythic }.count, 8)
        XCTAssertEqual(web.lines.filter { $0.kind == .pair }.count, 153)
        XCTAssertEqual(web.lines.filter { $0.kind == .recipe }.count, 16)
        XCTAssertEqual(Set(web.stars.map(\.id)).count, web.stars.count, "no duplicate stars")
    }

    func testHybridSitsAThirdOfTheWayFromItsBody() {
        guard let owlcat = web.star("owlcat"), let cat = web.star("cat"), let owl = web.star("owl") else { return XCTFail() }
        XCTAssertEqual(owlcat.x, cat.x + (owl.x - cat.x) / 3, accuracy: 1e-9)
        XCTAssertEqual(owlcat.y, cat.y + (owl.y - cat.y) / 3, accuracy: 1e-9)
        let catowl = web.stars.first { $0.parents == ["cat", "owl"] }!
        XCTAssertLessThan(hypot(catowl.x - owl.x, catowl.y - owl.y), hypot(catowl.x - cat.x, catowl.y - cat.y))
    }

    func testMythicsAreInside() {
        for s in web.stars where s.kind == .mythic { XCTAssertLessThan(hypot(s.x, s.y), 0.5, s.id) }
        for s in web.stars where s.kind == .base { XCTAssertEqual(hypot(s.x, s.y), 1, accuracy: 1e-9) }
    }

    func testProgressAndTapping() {
        var state = GameState(createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        state.discovered = ["fox", "owlcat", "not-a-species"]
        var k = Wanderkin(species: "fox", hatchedAt: state.createdAt, isFirstKin: true, fromEgg: .starter)
        k.morph = .shadow
        state.kin = [k]
        let p = web.progress(state)
        XCTAssertEqual(p.discovered, ["fox", "owlcat"])
        XCTAssertEqual(p.owned["fox"], 1)
        XCTAssertEqual(p.morphs["fox"], [.shadow])
        let fox = web.star("fox")!
        XCTAssertEqual(web.nearest(x: fox.x + 0.001, y: fox.y, radius: 0.02)?.id, "fox")
        XCTAssertNil(web.nearest(x: 0.0, y: 0.0, radius: 0.0001))
    }
}
