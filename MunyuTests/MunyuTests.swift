//
//  MunyuTests.swift
//  MunyuTests
//
//  Created by 佐川晴海 on 2019/04/27.
//  Copyright © 2019 佐川晴海. All rights reserved.
//

import XCTest
import SceneKit
import AVFoundation
import simd
@testable import Munyu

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
                    for s in world.surfaces where s.height > floor.height && s.contains(foe.position, margin: 0.4) {
                        bad.insert("cliff \(s.center) \(s.radius)")
                    }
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

    func testEveryCourseHasAChiefOnOpenGround() throws {
        for stage in Stage.courses {
            let spec = try XCTUnwrap(stage.chief, stage.name)
            let world = CandyIsland(stage)
            let floor = world.surfaces[spec.surface]
            XCTAssertNil(floor.candy, stage.name)
            XCTAssertNotEqual(spec.surface, stage.summit, stage.name)
            let top = stage.surfaces.filter { $0.contains(spec.center) }.map(\.height).max()
            XCTAssertEqual(floor.height, top, stage.name)
            let chief = spec.spawn(on: floor)
            XCTAssertTrue(chief.chief)
            XCTAssertGreaterThanOrEqual(chief.fullHealth, 3)
            var bad = Set<String>()
            for frame in 0..<2700 {
                let a = Float(frame) * 0.004
                let bait = spec.center + GroundPoint(sin(a), cos(a)) * 4
                chief.patrol(Float(frame) * step, player: bait.at(floor.height), dt: step)
                // The whole body, not only its centre, stays on its cake.
                if !floor.contains(chief.position, margin: -chief.reach) { bad.insert("edge") }
                for s in world.surfaces where s.height > floor.height && s.contains(chief.position, margin: chief.reach) {
                    bad.insert("cliff \(s.center)")
                }
                for solid in world.solids where simd_distance(solid.center, chief.position) < solid.radius + chief.reach {
                    bad.insert("tree \(solid.center)")
                }
            }
            XCTAssertEqual(bad, [], stage.name)
        }
    }

    func testEachCourseHasItsOwnCast() throws {
        let pairs: [(Stage, SweetFoe.Kind, SweetFoe.Kind)] = [
            (.island, .honeyBee, .sprout), (.jelly, .sodaCrab, .sodaFish),
            (.ice, .walrus, .penguin), (.chocolate, .lavaDrake, .emberPudding),
            (.night, .moonOwl, .comet)
        ]
        XCTAssertEqual(pairs.count, Stage.courses.count)
        for (stage, leader, local) in pairs {
            let spec = try XCTUnwrap(stage.chief)
            XCTAssertEqual(spec.kind, leader)
            XCTAssertTrue(Story.arrival(stage.id)?.beats.last?.text.contains(spec.name) == true)
            for course in Stage.courses {
                let kinds = course.foes.compactMap { spot -> SweetFoe.Kind? in
                    guard case .sweet(let kind, _) = spot.kind else { return nil }
                    return kind
                }
                XCTAssertFalse(kinds.contains { $0.chief })
                let count = kinds.filter { $0 == local }.count
                if course.id == stage.id {
                    XCTAssertGreaterThanOrEqual(count, 3, stage.name)
                } else {
                    XCTAssertEqual(count, 0, course.name)
                }
            }
        }
    }

    func testEveryChiefCanBeStompedAndRestored() throws {
        for stage in Stage.courses {
            let spec = try XCTUnwrap(stage.chief)
            let floor = stage.surfaces[spec.surface]
            let foe = spec.spawn(on: floor)
            // A fully charged jump from plain ground, with clearance for the player's feet.
            let peak = floor.height + 10.6 * 10.6 / (2 * stage.gravity) - 0.1
            for remaining in (0..<foe.fullHealth).reversed() {
                var window = 0
                for _ in 0..<720 {
                    foe.patrol(0, player: spec.center.at(floor.height), dt: step)
                    window = !foe.spiky && foe.top < peak && foe.cooldown == 0 ? window + 1 : 0
                    if window >= 36 { break }
                }
                XCTAssertGreaterThanOrEqual(window, 36, stage.name)
                foe.strike(from: foe.position)
                foe.strike(from: foe.position)
                XCTAssertEqual(foe.health, remaining, stage.name)
                foe.reset(remaining: remaining)
                XCTAssertEqual(foe.health, remaining)
                XCTAssertNil(foe.takeImpact())
            }
            XCTAssertTrue(foe.defeated)
            foe.reset(remaining: .max)
            XCTAssertEqual(foe.health, foe.fullHealth)
        }
    }

    func testBeeLocksItsTargetBeforeDiving() {
        let bee = SweetFoe(.honeyBee, home: .zero, roam: 3, height: 0, phase: 0)
        for _ in 0..<90 { bee.patrol(0, player: .init(2, 0, 0), dt: step) }
        XCTAssertGreaterThan(bee.base, 2)
        for _ in 0..<108 { bee.patrol(0, player: .init(-2, 0, 0), dt: step) }
        XCTAssertEqual(bee.position.x, 2, accuracy: 0.01)
        XCTAssertLessThan(bee.base, 0.3)
    }

    func testFireTracksTheStompWindow() throws {
        for kind in [SweetFoe.Kind.lavaDrake, .emberPudding] {
            let foe = SweetFoe(kind, home: .zero, roam: 1, height: 0, phase: 0)
            let flame = try XCTUnwrap(foe.node.childNode(withName: "Flame", recursively: true))
            XCTAssertTrue(foe.spiky)
            var safe = 0
            for _ in 0..<396 {
                foe.patrol(0, player: .zero, dt: step)
                XCTAssertEqual(flame.isHidden, !foe.spiky)
                if !foe.spiky { safe += 1 }
            }
            XCTAssertGreaterThan(safe, 135)
            XCTAssertTrue(foe.spiky)
        }
    }

    func testChiefTakesSeveralStomps() {
        let chief = SweetFoe(.honeyBee, home: .zero, roam: 2, height: 0, phase: 0)
        let normal = SweetFoe(.mochi, home: .zero, roam: 2, height: 0, phase: 0)
        XCTAssertGreaterThan(chief.reach, normal.reach)
        XCTAssertGreaterThan(chief.top, normal.top)
        var hits = 0
        while !chief.defeated && hits < 10 {
            chief.strike(from: .init(0.1, 0))
            hits += 1
            for _ in 0..<120 { chief.patrol(0, player: .init(9, 0, 9), dt: step) }
        }
        XCTAssertEqual(hits, 4)
    }

    func testCrabChiefShakesItsLedgeOnLanding() {
        let crab = SweetFoe(.sodaCrab, home: .zero, roam: 2, height: 0, phase: 0)
        var waves = 0
        for frame in 0..<Int(6 / step) {
            crab.patrol(Float(frame) * step, player: .init(1, 0, 1), dt: step)
            if let radius = crab.takeImpact() {
                waves += 1
                XCTAssertGreaterThan(radius, crab.reach)
                XCTAssertEqual(crab.base, 0, "The wave starts on the ground")
            }
        }
        XCTAssertGreaterThanOrEqual(waves, 2)
        XCTAssertNil(crab.takeImpact(), "Each landing is reported once")
    }

    func testWalrusChargesThenSpinsDizzy() {
        let walrus = SweetFoe(.walrus, home: .zero, roam: 3, height: 0, phase: 0)
        let player = SIMD3<Float>(0, 0, 2.5)
        var farthest: Float = 0
        for frame in 0..<Int(5 / step) {
            walrus.patrol(Float(frame) * step, player: player, dt: step)
            farthest = max(farthest, walrus.position.y)
            XCTAssertLessThanOrEqual(simd_length(walrus.position), 3.001)
        }
        XCTAssertGreaterThan(farthest, 2, "It slides at the rider")
    }

    func testWalrusWaddlesHomeWhenTheRiderLeaves() {
        let walrus = SweetFoe(.walrus, home: .zero, roam: 3, height: 0, phase: 0)
        // Lure it to the rim, then walk far away.
        for frame in 0..<Int(4 / step) {
            walrus.patrol(Float(frame) * step, player: .init(0, 0, 2.5), dt: step)
        }
        let away = SIMD3<Float>(40, 0, 40)
        for frame in 0..<Int(6 / step) {
            walrus.patrol(Float(frame) * step, player: away, dt: step)
        }
        // Once home it stays there instead of charging from rim to rim.
        for frame in 0..<Int(4 / step) {
            walrus.patrol(Float(frame) * step, player: away, dt: step)
            XCTAssertLessThan(simd_length(walrus.position), 0.35)
        }
    }

    func testMoonOwlSinksWithinReach() {
        let owl = SweetFoe(.moonOwl, home: .zero, roam: 2, height: 0, phase: 0)
        var lowest: Float = .infinity, highest: Float = 0
        var crossedCenter = false
        for frame in 0..<Int(6 / step) {
            owl.patrol(Float(frame) * step, player: .init(5, 0, 5), dt: step)
            lowest = min(lowest, owl.top)
            highest = max(highest, owl.top)
            if owl.base < 0.25 && simd_length(owl.position) < 0.1 { crossedCenter = true }
        }
        XCTAssertTrue(crossedCenter)
        XCTAssertLessThan(lowest, 2.2, "Low enough to stomp from a jump")
        XCTAssertGreaterThan(highest, 4, "Out of reach the rest of the time")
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

    /// Walks a grid over the real ground, then jumps from wherever that leads.
    func testEveryPlaceCanBeReached() {
        struct Cell: Hashable { let x: Int, z: Int }
        let size: Float = 0.8
        for stage in Stage.ID.allCases.map(Stage.named) {
            let all = stage.surfaces
            func point(_ c: Cell) -> GroundPoint { .init(Float(c.x), Float(c.z)) * size }
            var tops = [Cell: Int]()
            for (i, s) in all.enumerated() {
                let reach = Int(s.radius / size) + 1
                let cx = Int((s.center.x / size).rounded()), cz = Int((s.center.y / size).rounded())
                for x in cx - reach...cx + reach {
                    for z in cz - reach...cz + reach {
                        let c = Cell(x: x, z: z)
                        guard s.contains(point(c), margin: -0.1) else { continue }
                        if let j = tops[c], all[j].height >= s.height { continue }
                        tops[c] = i
                    }
                }
            }
            for t in stage.trees {
                for c in tops.keys where simd_distance(point(c), .init(t.x, t.z)) < 0.6 { tops[c] = nil }
            }
            let cells = Dictionary(grouping: tops.keys) { tops[$0]! }
            var seen = Set<Cell>(), queue = [Cell](), reached = Set<Int>()
            func visit(_ c: Cell) {
                guard let i = tops[c], seen.insert(c).inserted else { return }
                reached.insert(i)
                queue.append(c)
            }
            visit(.init(x: Int((stage.spawn.x / size).rounded()), z: Int((stage.spawn.y / size).rounded())))
            var tried = [Int: Int]()
            while true {
                while let c = queue.popLast() {
                    for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let next = Cell(x: c.x + dx, z: c.z + dz)
                        if let j = tops[next], all[j].height - all[tops[c]!].height <= 0.6 { visit(next) }
                    }
                }
                guard tried[0] != seen.count else { break }
                tried[0] = seen.count
                for (j, s) in all.enumerated() where !reached.contains(j) {
                    let near = seen.contains { c in
                        let from = all[tops[c]!]
                        // Charging on a pad draws the rider to its centre.
                        let start = from.candy == nil ? point(c) : from.center
                        return simd_distance(start, s.center) - s.radius
                            <= range(from: from, rise: s.height - from.height, gravity: stage.gravity)
                    }
                    if near { cells[j]?.forEach(visit) }
                }
            }
            let hidden = all.indices.filter { !reached.contains($0) && cells[$0] != nil }
            XCTAssertEqual(hidden, stage.towers, "\(stage.id)")
            for key in stage.drops + [stage.summit] + [stage.secret, stage.chief?.surface].compactMap({ $0 }) {
                XCTAssertTrue(reached.contains(key), "\(stage.id) \(key)")
            }
        }
    }

    func testLayoutsAreConsistent() {
        for stage in Stage.ID.allCases.map(Stage.named) {
            XCTAssertTrue(stage.surfaces[0].contains(stage.spawn, margin: -0.6), "\(stage.id)")
            for t in stage.trees {
                XCTAssertTrue(stage.surfaces[t.surface].contains(.init(t.x, t.z), margin: -0.5), "\(stage.id) tree \(t.x) \(t.z)")
            }
            for key in stage.movers.keys { XCTAssertNotNil(stage.surfaces[key].candy) }
            // Nothing solid may stand where the rider starts or a berry waits.
            let open = [stage.spawn] + (stage.drops + [stage.summit]).map { stage.surfaces[$0].center }
            for p in open {
                for t in stage.trees { XCTAssertGreaterThan(simd_distance(p, .init(t.x, t.z)), 1.1, "\(stage.id) \(p)") }
            }
            // Trees and enemies belong on the surface that is actually on top there.
            for (key, p) in stage.trees.map({ ($0.surface, GroundPoint($0.x, $0.z)) }) + stage.foes.map({ ($0.surface, $0.center) }) {
                let top = stage.surfaces.filter { $0.contains(p) }.map(\.height).max()
                XCTAssertEqual(stage.surfaces[key].height, top, "\(stage.id) \(p)")
            }
        }
    }

    func testCourseObjectivesMatchTheirTerrain() {
        for stage in Stage.courses {
            XCTAssertEqual(Set(stage.drops).count, 5)
            XCTAssertFalse(stage.drops.contains(stage.summit))
            for key in stage.drops {
                let surface = stage.surfaces[key]
                XCTAssertNil(stage.movers[key], "Markers are fixed to the terrain")
                switch stage.id {
                case .jelly:
                    guard case .jelly = surface.candy else { XCTFail("Missing landing pad"); continue }
                case .chocolate:
                    XCTAssertEqual(surface.candy, .wax)
                case .ice:
                    XCTAssertGreaterThan(surface.height, stage.surfaces[stage.summit].height)
                    XCTAssertGreaterThan(surface.radius, 2.35)
                case .night:
                    XCTAssertNil(surface.candy)
                    XCTAssertLessThan(stage.gravity, Stage.island.gravity)
                default: break
                }
            }
        }
    }

    func testEnoughBerriesForEveryPainting() {
        let shown = Stage.hub.paintings.map(\.stage)
        XCTAssertEqual(Set(shown), Set(Stage.courses.map(\.id)))
        var available = 0
        for course in Stage.courses.sorted(by: { $0.price < $1.price }) {
            XCTAssertLessThanOrEqual(course.price, available)
            available += BerryBook.Berry.allCases.count
        }
    }

    func testEveryCourseHasAllFourBerrySources() throws {
        let previous = SaveFile.current
        let domain = "MunyuTests.Berries"
        let store = try XCTUnwrap(UserDefaults(suiteName: domain))
        store.removePersistentDomain(forName: domain)
        SaveFile.current = SaveFile(id: 1, store: store)
        defer {
            SaveFile.current = previous
            store.removePersistentDomain(forName: domain)
        }
        XCTAssertEqual(BerryBook.limit, 20)
        for stage in Stage.courses {
            let world = CandyIsland(stage)
            let secret = try XCTUnwrap(stage.secret, stage.name)
            let pad = stage.surfaces[secret]
            XCTAssertEqual(pad.candy, .macaron(0xffd24f), stage.name)
            XCTAssertNotNil(world.secretBerry.parent, stage.name)
            XCTAssertEqual(world.secretBerry.simdPosition, pad.center.at(pad.height + 1.25), stage.name)
            XCTAssertNotEqual(secret, stage.summit, stage.name)
            XCTAssertFalse(stage.foes.isEmpty, stage.name)
            switch stage.goal {
            case .berry:
                XCTAssertNotNil(world.goalBerry.parent, stage.name)
                XCTAssertTrue(world.goalBerry.isHidden, stage.name)
                XCTAssertEqual(world.goalBerry.simdPosition, world.finish.at(world.arena.height + 1.25), stage.name)
            case .king:
                XCTAssertTrue(world.arena.contains(world.kingStart), stage.name)
            case .none:
                XCTFail(stage.name)
            }
        }
    }

    func testBerriesAreCountedOnce() {
        let store = UserDefaults(suiteName: "StageTests")!
        store.removePersistentDomain(forName: "StageTests")
        XCTAssertEqual(BerryBook.opening(in: store), .hub)
        XCTAssertTrue(BerryBook.award(.foes, .ice, in: store))
        XCTAssertFalse(BerryBook.award(.foes, .ice, in: store))
        XCTAssertTrue(BerryBook.award(.goal, .island, in: store))
        XCTAssertEqual(BerryBook.total(in: store), 2)
        XCTAssertEqual(BerryBook.row(.ice, in: store), "○🍓○○")
        store.removePersistentDomain(forName: "StageTests")
    }

    func testOldRunsCarryOver() {
        let store = UserDefaults(suiteName: "StageTests")!
        store.removePersistentDomain(forName: "StageTests")
        store.set(0b101, forKey: "stars.night")
        XCTAssertEqual(BerryBook.row(.night, in: store), "🍓○🍓○")
        XCTAssertEqual(BerryBook.total(in: store), 2)
        store.set(3, forKey: "islandDew")
        store.set(3, forKey: "islandKing")
        XCTAssertEqual(BerryBook.opening(in: store), .island)
        store.set(0, forKey: "islandKing")
        XCTAssertEqual(BerryBook.opening(in: store), .hub)
        XCTAssertTrue(BerryBook.has(.goal, .island, in: store))
        store.removePersistentDomain(forName: "StageTests")
    }
}

final class JumpTrickTests: XCTestCase {
    func testThirdTimedJumpIsATripleJump() {
        var chain = JumpChain()
        XCTAssertEqual(chain.jump(pressed: 0, released: 0.1, landed: -5, running: true), 1)
        XCTAssertEqual(chain.jump(pressed: 1.1, released: 1.2, landed: 1, running: true), 2)
        XCTAssertEqual(chain.jump(pressed: 2.1, released: 2.2, landed: 2, running: true), 3)
        // Somersaults keep coming while the timing holds…
        XCTAssertEqual(chain.jump(pressed: 3.1, released: 3.2, landed: 3, running: true), 3)
        XCTAssertEqual(chain.jump(pressed: 4.1, released: 4.2, landed: 4, running: true), 3)
        // …and one late press starts the run over.
        XCTAssertEqual(chain.jump(pressed: 5.6, released: 5.7, landed: 5, running: true), 1)
        XCTAssertEqual(chain.jump(pressed: 6.1, released: 6.2, landed: 6, running: true), 2)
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

final class KingTests: XCTestCase {
    func testKingStaysWhereThePlayerLeftIt() {
        let king = IronGuard(center: .init(0, 0.4), path: .zero, height: 2, phase: 0, king: true)
        var moved = false
        for _ in 0..<900 {
            king.confront(.init(4, 3), dt: 1.0 / 90)
            if simd_distance(king.position, .init(0, 0.4)) > 1.5 { moved = true; break }
        }
        XCTAssertTrue(moved, "突進の途中")
        king.strike(from: .init(4, 3))
        let place = king.position
        king.calm()
        XCTAssertEqual(king.position, place)
        XCTAssertEqual(king.health, 2)
        for _ in 0..<60 { king.confront(.init(4, 3), dt: 1.0 / 90) }
        XCTAssertEqual(king.position, place, "戻ってすぐには突進しない")
    }
}

final class SaveFileTests: XCTestCase {
  private let names = ["SaveTestsA", "SaveTestsB"]
  private var files = [SaveFile]()

  override func setUp() {
    files = names.enumerated().map { i, name in
      let store = UserDefaults(suiteName: name)!
      store.removePersistentDomain(forName: name)
      return SaveFile(id: i, store: store)
    }
  }
  override func tearDown() {
    for name in names { UserDefaults(suiteName: name)!.removePersistentDomain(forName: name) }
  }

  func testThreeFilesAndTheFirstKeepsTheOldRun() {
    XCTAssertEqual(SaveFile.all.map(\.id), [1, 2, 3])
    XCTAssertTrue(SaveFile.all[0].store === UserDefaults.standard)
  }

  func testFilesDoNotShareProgress() {
    let (a, b) = (files[0], files[1])
    XCTAssertTrue(a.isEmpty)
    BerryBook.award(.goal, .island, in: a.store)
    Story.finish(Story.opening, in: a.store)
    a.enter(.ice)
    XCTAssertFalse(a.isEmpty)
    XCTAssertEqual(BerryBook.opening(in: a.store), .ice)
    XCTAssertTrue(b.isEmpty)
    XCTAssertEqual(BerryBook.total(in: b.store), 0)
    XCTAssertEqual(BerryBook.opening(in: b.store), .hub)
    XCTAssertEqual(Story.due(at: .hub, in: b.store)?.id, "opening")
  }

  func testErasingForgetsTheRunButKeepsTheSettings() {
    let file = files[0]
    for id in Stage.ID.allCases {
      for name in ["Dew", "Lives", "Guards", "King", "Chief", "Carried"] { file.store.set(1, forKey: id.rawValue + name) }
      BerryBook.award(.foes, id, in: file.store)
    }
    Story.finish(Story.opening, in: file.store)
    file.enter(.night)
    file.stamp()
    let settings = ["quiet", "islandAutoTurn", "bestStairs", "stairs"]
    for key in settings { file.store.set(1, forKey: key) }
    file.erase()
    XCTAssertTrue(file.isEmpty)
    XCTAssertNil(file.store.object(forKey: "iceChief"))
    XCTAssertNil(file.store.object(forKey: "iceCarried"))
    XCTAssertNil(file.savedAt)
    XCTAssertEqual(BerryBook.total(in: file.store), 0)
    XCTAssertEqual(BerryBook.opening(in: file.store), .hub)
    for key in settings { XCTAssertEqual(file.store.integer(forKey: key), 1, key) }
  }
}

final class StoryTests: XCTestCase {
  private var store: UserDefaults!

  override func setUp() {
    store = UserDefaults(suiteName: "StoryTests")
    store.removePersistentDomain(forName: "StoryTests")
  }
  override func tearDown() { store.removePersistentDomain(forName: "StoryTests") }

  @MainActor
  func testFirstCaptionWaitsForTheCourseToRender() throws {
    let previous = SaveFile.current
    let muted = Feedback.shared.quiet
    SaveFile.current = SaveFile(id: 1, store: store)
    defer {
      SaveFile.current = previous
      Feedback.shared.quiet = muted
    }
    Story.finish(Story.opening)
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIViewController()
    let view = IslandView(stage: .ice, muted: true)
    view.frame = window.bounds
    view.setup()
    let panel = try XCTUnwrap(view.subviews.compactMap { $0 as? StoryPanel }.first)
    let cover = try XCTUnwrap(view.subviews.last)
    // Simulate a first frame that takes longer than the entire fade.
    RunLoop.main.run(until: Date() + 0.7)
    XCTAssertEqual(cover.alpha, 1)
    XCTAssertTrue(panel.isHidden)
    XCTAssertEqual(panel.shown, 0)

    window.makeKeyAndVisible()
    window.rootViewController?.view.addSubview(view)
    defer { view.removeFromSuperview(); window.isHidden = true }
    let deadline = Date() + 8
    while panel.shown == 0 && Date() < deadline { RunLoop.main.run(until: Date() + 0.01) }
    XCTAssertEqual(cover.alpha, 0)
    XCTAssertFalse(panel.isHidden)
    XCTAssertGreaterThan(panel.shown, 0, "Captions still advance when muted")
    panel.skip?()
    XCTAssertTrue(panel.isHidden)
    XCTAssertNil(Story.due(at: .ice))
  }

  func testOpeningComesFirstAndOnlyOnce() {
    XCTAssertNil(Story.due(at: .island, in: store), "The castle tells the opening first")
    XCTAssertEqual(Story.due(at: .hub, in: store)?.id, "opening")
    Story.finish(Story.opening, in: store)
    XCTAssertNil(Story.due(at: .hub, in: store))
  }

  func testEveryCourseExplainsItselfOnce() throws {
    Story.finish(Story.opening, in: store)
    for course in Stage.courses {
      let tale = try XCTUnwrap(Story.due(at: course.id, in: store), course.name)
      XCTAssertFalse(tale.beats.isEmpty)
      Story.finish(tale, in: store)
      XCTAssertNil(Story.due(at: course.id, in: store))
      XCTAssertFalse(Story.aftermath(course.id).isEmpty)
      XCTAssertEqual(Story.duel(course.id) != nil, course.goal == .king, course.name)
    }
  }

  func testEndingsFollowTheKingAndTheLastBerry() {
    Story.finish(Story.opening, in: store)
    BerryBook.award(.goal, .night, in: store)
    XCTAssertEqual(Story.due(at: .hub, in: store)?.id, "ending")
    Story.finish(Story.ending, in: store)
    XCTAssertNil(Story.due(at: .hub, in: store))
    for course in Stage.courses {
      for berry in BerryBook.Berry.allCases { BerryBook.award(berry, course.id, in: store) }
    }
    XCTAssertEqual(Story.due(at: .hub, in: store)?.id, Story.homecoming.id)
    XCTAssertEqual(Story.colour(in: store), 1, accuracy: 0.001)
  }

  func testErrandNamesTheNextPainting() {
    XCTAssertTrue(Story.errand(in: store).contains(Stage.jelly.name))
    BerryBook.award(.goal, .island, in: store)
    XCTAssertTrue(Story.errand(in: store).contains(Stage.ice.name))
  }
}

final class BabbleTests: XCTestCase {
  private let line = "ふにゃふにゃなんて 大きらいだ！\nほんとう？"

  func testOneSyllableForEveryLetterAndNoneForPunctuation() {
    let babble = Babble(line, by: .munyu)
    XCTAssertEqual(babble.letters.count, line.count)
    for (character, letter) in zip(line, babble.letters) {
      XCTAssertEqual(letter.vowel == nil, " ！？\n".contains(character), "\(character)")
    }
    XCTAssertEqual(babble.letters[0].vowel, "u")
    XCTAssertEqual(babble.spoken(at: -1), 0)
    XCTAssertEqual(babble.spoken(at: babble.duration), line.count)
  }

  func testVoicesAreAudibleAndNeverClip() {
    var depth = [Beat.Speaker: Double]()
    for speaker in [Beat.Speaker.none, .king, .munyu] {
      let babble = Babble(line, by: speaker)
      let sound = babble.samples()
      let peak = sound.map(abs).max() ?? 0
      XCTAssertGreaterThan(peak, 0.1)
      XCTAssertLessThanOrEqual(peak, babble.voice.volume)
      XCTAssertEqual(babble.wave().count, 44 + sound.count * 2)
      // How much of the sound is left below 250 Hz.
      var low = 0.0, kept = 0.0
      for sample in sound {
        low += (sample - low) * 0.063
        kept += low * low
      }
      depth[speaker] = kept / sound.reduce(0) { $0 + $1 * $1 }
    }
    XCTAssertGreaterThan(depth[.king]!, 1.5 * depth[.munyu]!, "The king speaks far lower")
  }

  func testNoLineOutstaysItsWelcome() {
    let tales =
      [Story.opening, Story.ending, Story.homecoming]
      + Stage.ID.allCases.compactMap(Story.arrival) + Stage.ID.allCases.compactMap(Story.duel)
    for beat in tales.flatMap(\.beats) {
      XCTAssertLessThan(Babble(beat.text, by: beat.speaker).duration, 4.5, beat.text)
    }
  }
}

/// A finger that can be put anywhere.
private final class Finger: UITouch {
  var point = CGPoint.zero
  override func location(in view: UIView?) -> CGPoint { point }
  override func previousLocation(in view: UIView?) -> CGPoint { point }
}

final class JumpGuideTests: XCTestCase {
  private func value<T>(_ name: String, of view: IslandView) throws -> T {
    try XCTUnwrap(Mirror(reflecting: view).children.first { $0.label == name }?.value as? T, name)
  }
  private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

  func testRiderLandsWhereTheGuidePoints() throws {
    Story.finish(Story.opening)
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIViewController()
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    let view = IslandView(stage: .hub)
    view.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
    window.rootViewController?.view.addSubview(view)
    view.setSound(muted: true)
    view.setup()
    wait(0.5)
    XCTAssertNil(view.flight)
    let stick = Finger(), button = Finger()
    stick.point = (try value("stick", of: view) as UIView).center
    button.point = (try value("jump", of: view) as UIView).center
    view.touchesBegan([stick], with: nil)
    stick.point.y -= 50
    view.touchesMoved([stick], with: nil)
    view.touchesBegan([button], with: nil)
    wait(1)
    let landing = try XCTUnwrap(view.flight?.landing)
    view.touchesEnded([button], with: nil)
    let start = Date()
    wait(0.1)
    XCTAssertNil(view.flight, "The guide goes away with the jump")
    var grounded = false
    while !grounded && Date().timeIntervalSince(start) < 4 {
      wait(0.004)
      grounded = Mirror(reflecting: view).children.first { $0.label == "floorID" }?.value as? Int != nil
    }
    let position: GroundPoint = try value("position", of: view)
    XCTAssertLessThan(simd_distance(position, .init(landing.point.x, landing.point.z)), 0.4)
    view.touchesEnded([stick], with: nil)
    view.removeFromSuperview()
  }
}

final class SoftGroundTests: XCTestCase {
  private func value<T>(_ name: String, of view: IslandView) throws -> T {
    try XCTUnwrap(Mirror(reflecting: view).children.first { $0.label == name }?.value as? T, name)
  }
  private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

  /// A spin drop leaves in the frame it lands, which used to skip the shaking.
  func testJellyKeepsShakingAfterASpinDrop() throws {
    Story.finish(Story.opening)
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIViewController()
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    let view = IslandView(stage: .hub)
    view.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
    window.rootViewController?.view.addSubview(view)
    defer { view.removeFromSuperview() }
    view.setSound(muted: true)
    view.setup()
    wait(0.5)
    let world: CandyIsland = try value("world", of: view)
    let key = try XCTUnwrap(
      world.surfaces.firstIndex { if case .jelly = $0.candy { return true } else { return false } })
    let pad = try XCTUnwrap(world.soft[key])
    let stick = Finger(), button = Finger()
    let middle = (try value("stick", of: view) as UIView).center
    button.point = (try value("jump", of: view) as UIView).center
    stick.point = middle
    view.touchesBegan([stick], with: nil)
    let walk = Date()
    while Date().timeIntervalSince(walk) < 8 {
      let delta = world.surfaces[key].center - (try value("position", of: view) as GroundPoint)
      if simd_length(delta) < 0.3 { break }
      let push = simd_normalize(delta) * min(1, simd_length(delta)) * 50
      stick.point = CGPoint(x: middle.x + CGFloat(push.x), y: middle.y + CGFloat(push.y))
      view.touchesMoved([stick], with: nil)
      wait(0.012)
    }
    view.touchesEnded([stick], with: nil)
    wait(0.5)
    XCTAssertEqual(try value("lastSurface", of: view), key)
    view.touchesBegan([button], with: nil)
    wait(0.85)
    view.touchesEnded([button], with: nil)
    wait(0.45)
    view.touchesBegan([button], with: nil)
    view.touchesEnded([button], with: nil)
    let spinning: Float? = try value("slam", of: view)
    XCTAssertNotNil(spinning)
    let top: Float = try value("y", of: view)
    XCTAssertGreaterThan(top, 1.5)
    let drop = Date()
    while Date().timeIntervalSince(drop) < 2, (try value("slam", of: view) as Float?) != nil { wait(0.004) }
    var pressed: CGFloat = 0, stretched: Float = 1
    let landed = Date()
    while Date().timeIntervalSince(landed) < 0.5 {
      pressed = max(pressed, pad.childNodes.first?.morpher?.weight(forTargetAt: 0) ?? 0)
      stretched = max(stretched, pad.simdScale.y)
      wait(0.004)
    }
    XCTAssertGreaterThan(pressed, 0.5)
    XCTAssertGreaterThan(stretched, 1.1)
    wait(1.5)
    XCTAssertEqual(pad.simdScale.y, 1, accuracy: 0.01)
  }
}

final class FeedbackTests: XCTestCase {
  func testStompsPlayTheRecordings() {
    let feedback = Feedback()
    func playing() -> String? {
      RunLoop.main.run(until: Date() + 0.15)
      let audio = Mirror(reflecting: feedback).children.first { $0.label == "audio" }?.value
      guard let clip = audio as? AVAudioPlayer, clip.isPlaying else { return nil }
      return clip.url?.lastPathComponent
    }
    // Request the very first sound before the other effects have been prepared.
    feedback.clang()
    XCTAssertEqual(playing(), "kan.mp3")
    feedback.stomp()
    XCTAssertEqual(playing(), "monyu.mp3")
    feedback.quiet = true
    feedback.clang()
    XCTAssertNil(playing())
  }

  func testEveryFootingLandsWithItsOwnSound() throws {
    var seen = Set<[Int]>()
    for kind in Feedback.Landing.allCases {
      let samples = Feedback.landingSamples(kind)
      XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 2, 1, "\(kind) clips")
      XCTAssertGreaterThan(samples.count, 2400, "\(kind) is too short to hear")
      XCTAssertTrue(seen.insert(samples.prefix(600).map { Int($0 * 1000) }).inserted, "\(kind)")
      XCTAssertNotNil(try? AVAudioPlayer(data: Feedback.wav(samples)))
      _ = try Feedback.landingPattern(kind, strength: 0.3)
    }
    XCTAssertEqual(Feedback.Landing(nil), .ground)
    XCTAssertEqual(Feedback.Landing(.jelly(0)), .jelly)
    XCTAssertEqual(Feedback.Landing(.slime(0)), .slime)
  }

  func testLandingDoesNotCutOffOtherSounds() {
    let feedback = Feedback()
    feedback.clang()
    feedback.land(.pudding)
    // Wait for the landing, which follows the clang on the same queue.
    let deadline = Date() + 1
    while Date() < deadline {
      RunLoop.main.run(until: Date() + 0.01)
      let land = Mirror(reflecting: feedback).children.first { $0.label == "landAudio" }?.value
      if (land as? AVAudioPlayer)?.isPlaying == true { break }
    }
    let voices = Dictionary(
      uniqueKeysWithValues: Mirror(reflecting: feedback).children.compactMap { child in
        child.label.map { ($0, child.value) }
      })
    XCTAssertEqual((voices["audio"] as? AVAudioPlayer)?.isPlaying, true)
    XCTAssertEqual((voices["landAudio"] as? AVAudioPlayer)?.isPlaying, true)
  }

  func testDamageShakesHarderThanAnyGesture() throws {
    let pattern = try Feedback.hurtPattern()
    // Long enough to feel as a rumble, short enough not to blur into the next hit.
    XCTAssertGreaterThan(pattern.duration, 0.3)
    XCTAssertLessThan(pattern.duration, 0.6)
  }

  func testDamagePlaysItsSoundUnlessMuted() {
    let feedback = Feedback()
    // Starting the haptic engine can hold the first sound back for a moment,
    // so look often until it starts, while the 0.17 s sound is still going.
    func starts() -> Bool {
      let deadline = Date() + 1
      while Date() < deadline {
        RunLoop.main.run(until: Date() + 0.01)
        let audio = Mirror(reflecting: feedback).children.first { $0.label == "audio" }?.value
        if (audio as? AVAudioPlayer)?.isPlaying == true { return true }
      }
      return false
    }
    feedback.hurt()
    XCTAssertTrue(starts())
    feedback.quiet = true
    feedback.hurt()
    XCTAssertFalse(starts())
  }
}
