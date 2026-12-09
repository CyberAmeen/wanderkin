import XCTest
@testable import WanderkinCore

final class ServerSyncTests: XCTestCase {
    private func kin(_ name: String?) -> Wanderkin {
        Wanderkin(id: UUID(), species: "fox", name: name, hatchedAt: Date(timeIntervalSince1970: 1_800_000_000),
                  isFirstKin: false, stepsTogether: 0, fromEgg: .gift)
    }

    func testNewAndRenamedKinArePendingRefusedAreNot() {
        let a = kin("Pip"), b = kin(nil), c = kin("Old"), d = kin(nil)
        var sync = ServerSync(uid: "u1")
        sync.apply(accepted: [a.id.uuidString, c.id.uuidString], refused: [d.id.uuidString: "refuse-taken"], kin: [a, c])
        var renamed = c
        renamed.name = "New"
        let pending = sync.pendingKin([a, b, renamed, d]).map(\.id)
        XCTAssertEqual(pending, [b.id, c.id])
    }

    func testPendingStepsNeverNegative() {
        var sync = ServerSync(uid: "u1")
        sync.syncedSteps = 500
        XCTAssertEqual(sync.pendingSteps(totalSteps: 1_200), 700)
        XCTAssertEqual(sync.pendingSteps(totalSteps: 100), 0)
    }

    func testUploadMatchesServerFields() {
        var k = kin("Pip")
        k.morph = .starlit
        k.starSeed = 42
        let u = k.serverUpload
        XCTAssertEqual(u["species"] as? String, "fox")
        XCTAssertEqual(u["fromEgg"] as? String, "gift")
        XCTAssertEqual(u["morph"] as? String, "starlit")
        XCTAssertEqual(u["starSeed"] as? String, "42")
        XCTAssertEqual(u["hatchedAt"] as? Int, 1_800_000_000_000)
    }

    func testFriendMergeKeepsUnsentLocalFriends() {
        let now = Date()
        let server = [Friend(code: "AAAA-BBBB", name: "Wanderer AAAA", addedAt: now, uid: "u2")]
        let local = [Friend(code: "AAAA-BBBB", name: "Wanderer AAAA", addedAt: now),
                     Friend(code: "CCCC-DDDD", name: "Wanderer CCCC", addedAt: now)]
        XCTAssertEqual(Friend.merge(server: server, local: local).map(\.code), ["AAAA-BBBB", "CCCC-DDDD"])
    }

    func testServerKinRoundTrips() {
        var k = kin("Pip")
        k.morph = .starlit
        k.starSeed = 7
        k.coat = "tabby"
        var d = k.serverUpload
        d["history"] = [["kind": "hatched", "date": 1_800_000_000_000, "wanderer": "Wanderer WK7Q"]]
        d["tradeCount"] = 1
        let back = Wanderkin(server: d)
        XCTAssertEqual(back?.id, k.id)
        XCTAssertEqual(back?.morph, .starlit)
        XCTAssertEqual(back?.starSeed, 7)
        XCTAssertEqual(back?.coat, "tabby")
        XCTAssertEqual(back?.history?.first?.wanderer, "Wanderer WK7Q")
        XCTAssertEqual(back?.tradeCount, 1)
        XCTAssertNil(Wanderkin(server: ["id": "nope", "species": "fox"]))
    }

    func testDailyLimitRefusalsAreRetried() {
        let a = kin(nil)
        var sync = ServerSync(uid: "u1")
        sync.apply(accepted: [], refused: [a.id.uuidString: "refuse-daily"], kin: [a])
        XCTAssertEqual(sync.pendingKin([a]).map(\.id), [a.id])
    }

    func testElderMergeQueuedOnlyWhenAllFourAreOnline() {
        let four = (0..<4).map { _ in UUID() }
        var sync = ServerSync(uid: "u1")
        for id in four.prefix(3) { sync.registered[id.uuidString] = "" }
        sync.queueElderMerge(keeper: four[0], others: Array(four.dropFirst()))
        XCTAssertNil(sync.pendingMerges)
        sync.registered[four[3].uuidString] = ""
        sync.queueElderMerge(keeper: four[0], others: Array(four.dropFirst()))
        XCTAssertEqual(sync.pendingMerges?.first?.first, four[0].uuidString)
        sync.finishMerge(sync.pendingMerges![0])
        XCTAssertNil(sync.pendingMerges)
        XCTAssertEqual(Set(sync.registered.keys), [four[0].uuidString])
    }
}
