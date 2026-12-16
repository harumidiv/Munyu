//
//  MunyuTests.swift
//  MunyuTests
//
//  Created by 佐川晴海 on 2019/04/27.
//  Copyright © 2019 佐川晴海. All rights reserved.
//

import XCTest
import simd
@testable import Munyu

class MunyuTests: XCTestCase {

    override func setUp() {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDown() {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }
    func testCollision(){
        let model = GameModelImpl()
        let position1 = ObjectPosition(x: 100, y: 100)
        let position2 = ObjectPosition(x: 150, y: 150)
        var range:Float = 80
        XCTAssertTrue(model.isCollision(item1: position1, item2: position2, range: range))
        
        range = 50
        XCTAssertFalse(model.isCollision(item1: position1, item2: position2, range: range))
    }
}

final class JumpPlanTests: XCTestCase {
    func testReachablePlatformsAndNoSkipping() {
        for step in 0..<420 {
            let plan = JumpPlan(step: step)
            let seconds = Double((plan.gap - JumpPlan.minimum) / JumpPlan.range)
            XCTAssertTrue(plan.hits(JumpPlan.distance(seconds)))
            XCTAssertFalse(plan.hits(JumpPlan.distance(0)))
            XCTAssertGreaterThan(plan.offset(2) - 1.37, JumpPlan.distance(1))
            XCTAssertEqual(JumpPlan(step: step + 1).offset(-1), -plan.gap)
        }
    }

    func testOverchargeAndShortJump() {
        XCTAssertTrue(JumpPlan(step: 0).hits(JumpPlan.distance(0.8)))
        XCTAssertFalse(JumpPlan(step: 1).hits(JumpPlan.distance(1.1)))
        XCTAssertFalse(JumpPlan(step: 0).hits(JumpPlan.distance(0.2)))
    }
}

final class SweetFoeTests: XCTestCase {
    private let step: Float = 1.0 / 90

    func testFoesStayOnOpenGround() {
        for stage in Stage.ID.allCases.map(Stage.named) {
            let world = CandyIsland(stage)
            for (i, spot) in stage.foes.enumerated() {
                let floor = world.surfaces[spot.surface]
                let foe = spot.spawn(height: floor.height, phase: Float(i) * 1.8)
                if case .sweet(.ghost, _) = spot.kind { continue }
                let name = "\(stage.id) foe \(i)"
                var bad = Set<String>()
                // Tempt it from every side for half a minute.
                for frame in 0..<2700 {
                    let a = Float(frame) * 0.004
                    let bait = spot.center + GroundPoint(sin(a), cos(a)) * 2.5
                    foe.patrol(Float(frame) * step, player: bait.at(floor.height), dt: step)
                    if !floor.contains(foe.position, margin: -0.5) { bad.insert("edge") }
                    for solid in world.solids where simd_distance(solid.center, foe.position) < solid.radius + 0.3 {
                        bad.insert("tree \(solid.center)")
                    }
                    for pad in world.surfaces where pad.candy != nil && simd_distance(pad.center, foe.position) < pad.radius + 0.4 {
                        bad.insert("pad \(pad.center)")
                    }
                }
                XCTAssertEqual(bad, [], name)
            }
        }
    }

    func testMochiShrinksThenDisappears() {
        let foe = SweetFoe(.mochi, home: .zero, roam: 1, height: 0, phase: 0)
        let reach = foe.reach
        foe.strike(from: .init(0.1, 0))
        XCTAssertEqual(foe.health, 1)
        XCTAssertLessThan(foe.reach, reach)
        foe.strike(from: .zero)
        XCTAssertEqual(foe.health, 1, "続けて当たっても1回と数える")
        for _ in 0..<90 { foe.patrol(0, player: .init(9, 0, 9), dt: step) }
        foe.strike(from: .zero)
        XCTAssertTrue(foe.defeated)
        foe.reset(remaining: .max)
        XCTAssertEqual(foe.health, 2)
    }

    func testKonpeitoOpensAStompWindow() {
        let foe = SweetFoe(.konpeito, home: .zero, roam: 0.5, height: 0, phase: 0)
        XCTAssertTrue(foe.spiky)
        var safe: Float = 0
        for _ in 0..<Int(4.4 / step) {
            foe.patrol(0, player: .zero, dt: step)
            if !foe.spiky { safe += step }
        }
        XCTAssertGreaterThan(safe, 1.5)
        XCTAssertLessThan(safe, 2.6)
    }

    func testGhostLeavesRoomToWalkUnderneath() {
        let foe = SweetFoe(.ghost, home: .zero, roam: 1.7, height: 2, phase: 0)
        for _ in 0..<900 {
            foe.patrol(0, player: .zero, dt: step)
            XCTAssertGreaterThan(foe.base, 3)
        }
    }
}

final class StageTests: XCTestCase {
    /// How far a rider gets by the time a jump comes down on a surface `rise` higher.
    private func range(from s: IslandSurface, rise: Float, gravity: Float) -> Float {
        let v: Float = s.candy == nil ? 10.6 : 13.05
        let d = v * v - 2 * gravity * (rise + 0.15)
        guard d > 0 else { return -.infinity }
        // The stick needs about a tenth of a second to take effect.
        return 5.65 * ((v + sqrt(d)) / gravity - 0.1) * 0.85
    }

    private func gap(_ a: IslandSurface, _ b: IslandSurface) -> Float {
        // The bridge is narrow, so its half width stands in for a radius.
        simd_distance(a.center, b.center) - a.radius - b.radius
    }

    func testEveryPlaceCanBeReached() {
        for stage in Stage.ID.allCases.map(Stage.named) {
            var reached: Set<Int> = [0]
            var queue = [0]
            while let i = queue.popLast() {
                let a = stage.surfaces[i]
                for (j, b) in stage.surfaces.enumerated() where !reached.contains(j) {
                    // Movers pass through their resting place, so waiting makes it reachable.
                    if gap(a, b) <= range(from: a, rise: b.height - a.height, gravity: stage.gravity) {
                        reached.insert(j)
                        queue.append(j)
                    }
                }
            }
            let needed = stage.drops + [stage.summit] + [stage.secret].compactMap { $0 }
            XCTAssertEqual(needed.filter { !reached.contains($0) }, [], "\(stage.id)")
            XCTAssertEqual(stage.surfaces.indices.filter { !reached.contains($0) }, stage.towers, "\(stage.id)")
        }
    }

    func testLayoutsAreConsistent() {
        for stage in Stage.ID.allCases.map(Stage.named) {
            XCTAssertTrue(stage.surfaces[0].contains(stage.spawn, margin: -0.6), "\(stage.id)")
            for t in stage.trees {
                XCTAssertTrue(stage.surfaces[t.surface].contains(.init(t.x, t.z), margin: -0.5), "\(stage.id) tree \(t.x) \(t.z)")
            }
            for key in stage.movers.keys { XCTAssertNotNil(stage.surfaces[key].candy) }
            // Nothing solid may stand where the rider comes back or a star waits.
            for (i, s) in stage.surfaces.enumerated() where s.candy == nil && !s.bridge {
                let p = i == 0 ? stage.spawn : s.center + (stage.returns[i] ?? .zero)
                for t in stage.trees { XCTAssertGreaterThan(simd_distance(p, .init(t.x, t.z)), 1.1, "\(stage.id) \(i)") }
            }
        }
    }

    func testEnoughStarsForEveryPainting() {
        let shown = Stage.hub.paintings.map(\.stage)
        XCTAssertEqual(Set(shown), Set(Stage.courses.map(\.id)))
        var available = 0
        for course in Stage.courses.sorted(by: { $0.price < $1.price }) {
            XCTAssertLessThanOrEqual(course.price, available)
            available += 3
        }
    }

    func testStarsAreCountedOnce() {
        let store = UserDefaults(suiteName: "StageTests")!
        store.removePersistentDomain(forName: "StageTests")
        XCTAssertEqual(StarBook.opening(in: store), .hub)
        XCTAssertTrue(StarBook.award(.foes, .ice, in: store))
        XCTAssertFalse(StarBook.award(.foes, .ice, in: store))
        XCTAssertTrue(StarBook.award(.goal, .island, in: store))
        XCTAssertEqual(StarBook.total(in: store), 2)
        XCTAssertEqual(StarBook.row(.ice, in: store), "☆★☆")
        store.removePersistentDomain(forName: "StageTests")
    }

    func testOldRunsCarryOver() {
        let store = UserDefaults(suiteName: "StageTests")!
        store.removePersistentDomain(forName: "StageTests")
        store.set(3, forKey: "islandDew")
        store.set(3, forKey: "islandKing")
        XCTAssertEqual(StarBook.opening(in: store), .island)
        store.set(0, forKey: "islandKing")
        XCTAssertEqual(StarBook.opening(in: store), .hub)
        XCTAssertTrue(StarBook.has(.goal, .island, in: store))
        store.removePersistentDomain(forName: "StageTests")
    }
}

final class JumpTrickTests: XCTestCase {
    func testThirdTimedJumpIsATripleJump() {
        var chain = JumpChain()
        XCTAssertEqual(chain.jump(pressed: 0, released: 0.1, landed: -5, running: true), 1)
        XCTAssertEqual(chain.jump(pressed: 1.1, released: 1.2, landed: 1, running: true), 2)
        XCTAssertEqual(chain.jump(pressed: 2.1, released: 2.2, landed: 2, running: true), 3)
        XCTAssertEqual(chain.jump(pressed: 3.1, released: 3.2, landed: 3, running: true), 1)
    }

    func testChainBreaks() {
        func second(wait: Double, hold: Double, running: Bool) -> Int {
            var chain = JumpChain()
            _ = chain.jump(pressed: 0, released: 0.1, landed: -5, running: true)
            return chain.jump(pressed: 1 + wait, released: 1 + wait + hold, landed: 1, running: running)
        }
        XCTAssertEqual(second(wait: 0.1, hold: 0.1, running: true), 2)
        XCTAssertEqual(second(wait: 0.4, hold: 0.1, running: true), 1, "間が空いた")
        XCTAssertEqual(second(wait: 0.1, hold: 0.8, running: true), 1, "長押しは大ジャンプ")
        XCTAssertEqual(second(wait: 0.1, hold: 0.1, running: false), 1, "止まっている")
    }

    func testOneWallCannotBeClimbedAlone() {
        var wall = WallHold()
        XCTAssertNil(wall.kick(at: 0))
        wall.touch(1, normal: .init(1, 0), at: 0)
        XCTAssertNil(wall.kick(at: 0.5), "離れてから時間がたった")
        XCTAssertEqual(wall.kick(at: 0.1), .init(1, 0))
        wall.spend()
        wall.touch(1, normal: .init(1, 0), at: 1)
        XCTAssertNil(wall.kick(at: 1))
        XCTAssertFalse(wall.slides(at: 1))
        wall.touch(2, normal: .init(-1, 0), at: 2)
        XCTAssertEqual(wall.kick(at: 2), .init(-1, 0))
        wall.spend()
        wall.touch(1, normal: .init(1, 0), at: 3)
        XCTAssertEqual(wall.kick(at: 3), .init(1, 0))
    }
}
