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
        let world = CandyIsland()
        for (i, spot) in CandyIsland.foes.enumerated() {
            let floor = world.surfaces[spot.surface]
            let foe = spot.spawn(height: floor.height, phase: Float(i) * 1.8)
            guard case .sweet(let kind, _) = spot.kind, kind != .ghost else { continue }
            // Tempt it from every side for half a minute.
            for frame in 0..<2700 {
                let a = Float(frame) * 0.004
                let bait = spot.center + GroundPoint(sin(a), cos(a)) * 2.5
                foe.patrol(Float(frame) * step, player: bait.at(floor.height), dt: step)
                XCTAssertTrue(floor.contains(foe.position, margin: -0.5), "foe \(i)")
                for solid in world.solids {
                    XCTAssertGreaterThan(simd_distance(solid.center, foe.position), solid.radius + 0.3, "foe \(i)")
                }
                for pad in world.surfaces where pad.candy != nil {
                    XCTAssertGreaterThan(simd_distance(pad.center, foe.position), pad.radius + 0.4, "foe \(i)")
                }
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
