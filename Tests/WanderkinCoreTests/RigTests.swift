import Foundation
import XCTest
@testable import WanderkinCore

final class RigTests: XCTestCase {
    static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Wanderkin/Resources")

    func loadRig(_ id: String = "small_quad") throws -> RigDefinition {
        let url = Self.resources.appendingPathComponent("Rigs/\(id).json")
        return try JSONDecoder().decode(RigDefinition.self, from: Data(contentsOf: url))
    }

    func loadSpec(_ name: String) throws -> CreatureSpec {
        let url = Self.resources.appendingPathComponent("Creatures/\(name)/creature.json")
        return try JSONDecoder().decode(CreatureSpec.self, from: Data(contentsOf: url))
    }

    func testRigDecodesWithAllFourAnimations() throws {
        let rig = try loadRig()
        XCTAssertEqual(rig.drawOrder.count, 9)
        XCTAssertTrue(rig.isOptional(.eyesClosed))
        for name in AnimationName.core { XCTAssertNotNil(rig.clip(name), name.rawValue) }
        XCTAssertNil(rig.clip(.fly)) // four-legged animals don't fly
        XCTAssertNil(rig.parent(of: .body))
        XCTAssertEqual(rig.parent(of: .ears), .head)
    }

    func testBuildOrderPutsParentsFirst() throws {
        let rig = try loadRig()
        let order = rig.buildOrder
        XCTAssertEqual(Set(order), Set(rig.drawOrder))
        for part in order {
            if let parent = rig.parent(of: part) {
                XCTAssertLessThan(order.firstIndex(of: parent)!, order.firstIndex(of: part)!)
            }
        }
    }

    func testEveryAnimalHasEveryPivotAndImage() throws {
        let folder = Self.resources.appendingPathComponent("Creatures")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }
        XCTAssertGreaterThanOrEqual(names.count, 3)
        for name in names {
            let spec = try loadSpec(name)
            let rig = try loadRig(spec.rig)
            XCTAssertGreaterThan(spec.legLength, 20, name) // axolotl legs are short (~49px)
            for part in rig.drawOrder where !rig.isOptional(part) {
                XCTAssertNotNil(spec.pivot(part) ?? rig.parent(of: part).flatMap { spec.pivot($0) }, "\(name) missing pivot \(part)")
                let png = Self.resources.appendingPathComponent("Creatures/\(name)/\(part.rawValue).png")
                XCTAssertTrue(FileManager.default.fileExists(atPath: png.path), png.path)
            }
        }
    }

    func testIdleStartsAtRest() throws {
        let pose = try loadRig().clip(.idle)!.pose(at: 0, metrics: [:])
        XCTAssertEqual(pose[.body].sy, 1, accuracy: 1e-9)
        XCTAssertEqual(pose[.nearFrontLeg], .rest)
    }

    func testHappyHopPeaksMidHop() throws {
        let happy = try loadRig().clip(.happy)!
        XCTAssertEqual(happy.pose(at: 0, metrics: [:]).root.dy, 0, accuracy: 1e-9)
        XCTAssertEqual(happy.pose(at: 0.3, metrics: [:]).root.dy, 70, accuracy: 1e-6)
    }

    func testSleepLiesDownByLegLength() throws {
        let sleep = try loadRig().clip(.sleep)!
        let pose = sleep.pose(at: 1, metrics: ["legLength": 100])
        XCTAssertEqual(pose[.body].dy, -82, accuracy: 1e-9)
        XCTAssertEqual(pose[.nearFrontLeg].dy, -82, accuracy: 1e-9)
        // Paws tucked under the belly (Amin, Dec 13: the old legs-stuck-out pose looked awful).
        XCTAssertEqual(pose[.nearFrontLeg].sy, 0.32, accuracy: 1e-9)
        XCTAssertEqual(pose[.nearFrontLeg].angle, 0, accuracy: 1e-9)
    }

    func testWalkLegsMoveOpposite() throws {
        let p = try loadRig().clip(.walk)!.pose(at: 0.175, metrics: [:])
        XCTAssertEqual(p[.nearFrontLeg].angle, 20, accuracy: 1e-6)
        XCTAssertEqual(p[.nearBackLeg].angle, -20, accuracy: 1e-6)
    }

    func testHappyReturnsToPreviousLoop() throws {
        let animator = Animator(rig: try loadRig(), metrics: [:])
        var changedTo: AnimationName?
        animator.onAutoChange = { changedTo = $0 }
        animator.play(.walk, at: 0)
        _ = animator.pose(at: 1)
        animator.play(.happy, at: 1)
        _ = animator.pose(at: 2)
        XCTAssertEqual(animator.current, .happy)
        _ = animator.pose(at: 3)
        XCTAssertEqual(animator.current, .walk)
        XCTAssertEqual(changedTo, .walk)
    }

    func testBlendStartsFromPreviousPose() throws {
        let animator = Animator(rig: try loadRig(), metrics: ["legLength": 100])
        animator.play(.walk, at: 0)
        let before = animator.pose(at: 0.175)
        animator.play(.sleep, at: 0.175)
        let start = animator.pose(at: 0.175)
        XCTAssertEqual(start[.nearFrontLeg].angle, before[.nearFrontLeg].angle, accuracy: 1e-9)
        let settled = animator.pose(at: 5)
        XCTAssertEqual(settled[.nearFrontLeg].angle, 0, accuracy: 1e-9)
        XCTAssertEqual(settled[.nearFrontLeg].sy, 0.32, accuracy: 1e-9)
    }

    func testEyesStayHiddenExceptBlinkAndSleep() throws {
        let animator = Animator(rig: try loadRig(), metrics: ["legLength": 100])
        animator.play(.idle, at: 0)
        XCTAssertEqual(animator.pose(at: 1)[.eyesClosed].alpha, 0, accuracy: 1e-9)
        animator.play(.happy, at: 1)
        XCTAssertEqual(animator.pose(at: 1.5)[.eyesClosed].alpha, 0, accuracy: 1e-9)
        animator.play(.sleep, at: 2)
        XCTAssertEqual(animator.pose(at: 5)[.eyesClosed].alpha, 1, accuracy: 1e-9)
    }

    func testIdleBlinks() throws {
        let idle = try loadRig().clip(.idle)!
        // blink period 3.7s, phase 0.5 -> eyes shut just after t = 1.85
        XCTAssertEqual(idle.pose(at: 1.86, metrics: [:])[.eyesClosed].alpha, 1, accuracy: 1e-9)
        XCTAssertEqual(idle.pose(at: 1.0, metrics: [:])[.eyesClosed].alpha, 0, accuracy: 1e-9)
    }

    func testBirdRigDecodesAndBuildsParentsFirst() throws {
        let rig = try loadRig("bird")
        XCTAssertEqual(rig.legs, [.nearLeg, .farLeg])
        XCTAssertEqual(rig.parent(of: .crest), .head)
        XCTAssertEqual(rig.parent(of: .nearWing), .body)
        for name in AnimationName.allCases { XCTAssertNotNil(rig.clip(name), name.rawValue) } // birds include fly
        let order = rig.buildOrder
        for part in order {
            if let parent = rig.parent(of: part) {
                XCTAssertLessThan(order.firstIndex(of: parent)!, order.firstIndex(of: part)!)
            }
        }
    }

    func testBirdSleepKeepsFeetOnGround() throws {
        let sleep = try loadRig("bird").clip(.sleep)!
        let p = sleep.pose(at: 1, metrics: ["legLength": 100])
        // leg top drops by dy, squashed leg length = sy * 100: the paw stays where it was (-100).
        XCTAssertEqual(p[.nearLeg].dy - p[.nearLeg].sy * 100, -100, accuracy: 1e-9)
    }

    func testTuningScalesOneChannel() throws {
        let walk = try loadRig().clip(.walk)!
        let p = walk.pose(at: 0.175, metrics: ["amp:near_front_leg.angle": 0.5])
        XCTAssertEqual(p[.nearFrontLeg].angle, 10, accuracy: 1e-6)
        XCTAssertEqual(p[.nearBackLeg].angle, -20, accuracy: 1e-6)
    }

    func testPerAnimationTuning() throws {
        let animator = Animator(rig: try loadRig(), metrics: ["amp:tail.angle": 0.5, "amp:happy:tail.angle": 1.5])
        XCTAssertEqual(animator.metrics(for: .happy)["amp:tail.angle"], 1.5)
        XCTAssertEqual(animator.metrics(for: .walk)["amp:tail.angle"], 0.5)
    }

    func testFlightWaveRisesHoldsAndLands() {
        XCTAssertEqual(Waves.value(.flight, u: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(Waves.value(.flight, u: 0.5), 1, accuracy: 1e-9)
        XCTAssertEqual(Waves.value(.flight, u: 1), 0, accuracy: 1e-9)
        XCTAssertEqual(Waves.value(.flight, u: 1.4), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(Waves.value(.flight, u: 0.2), 0.5)
    }
}
