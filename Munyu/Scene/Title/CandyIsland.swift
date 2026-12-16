import SceneKit

typealias GroundPoint = SIMD2<Float>

extension GroundPoint {
  func at(_ height: Float) -> SIMD3<Float> { SIMD3(x, height, y) }
}

struct IslandSurface {
  let center: GroundPoint
  let radius: Float
  let height: Float
  var candy: Footing? = nil
  var bridge: Bool = false

  func contains(_ p: GroundPoint, margin: Float = 0) -> Bool {
    let offset = p - center
    if bridge { return abs(offset.x) <= radius + margin && abs(offset.y) <= 1.1 + margin }
    return simd_length_squared(offset) <= (radius + margin) * (radius + margin)
  }
}

final class CandyIsland {
  // The same layout drives rendering, collisions, checkpoints and the compass.
  let spawn = GroundPoint(0, 11.45)
  var finish: GroundPoint { surfaces[6].center }
  let surfaces: [IslandSurface] = [
    .init(center: .init(0, 6.6), radius: 7.1, height: 0),
    .init(center: .init(-8.9, 5.35), radius: 4.12, height: 0.12),
    .init(center: .init(9.9, 5.4), radius: 4.12, height: 0.26),
    .init(center: .init(0, 0), radius: 3.35, height: 1.85),
    .init(center: .init(-8.8, -4.2), radius: 3.97, height: 2.25),
    .init(center: .init(9.2, -4.2), radius: 3.97, height: 1.84),
    .init(center: .init(0, -25.4), radius: 7.15, height: 7.06),
    .init(center: .init(6.15, 5.4), radius: 2.05, height: 0.28, bridge: true),
    .init(center: .init(0, 5.85), radius: 1.46, height: 0.58, candy: .macaron(0xff83a6)),
    .init(center: .init(-8.8, 1), radius: 1.13, height: 0.84, candy: .pudding),
    .init(center: .init(9.75, 4.65), radius: 1.25, height: 0.86, candy: .wax),
    .init(center: .init(9.55, 0.85), radius: 1.29, height: 0.98, candy: .foam),
    .init(center: .init(-4.38, -1.85), radius: 1.22, height: 2.48, candy: .slime(0x61e6a2)),
    .init(center: .init(4.62, -1.75), radius: 1.17, height: 2.35, candy: .jelly(0x3cc5ff)),
    .init(center: .init(0, -2.03), radius: 1.14, height: 2.48, candy: .jelly(0xff9960)),
    .init(center: .init(0, -5.41), radius: 1.46, height: 3.76, candy: .macaron(0xac85ee)),
    // Four orchards at the far ends of two loops, then the last rest stop.
    .init(center: .init(-21.6, 6.3), radius: 4.7, height: 1.55),
    .init(center: .init(22, 6.2), radius: 4.7, height: 1.67),
    .init(center: .init(-19.5, -8.25), radius: 4.88, height: 3.75),
    .init(center: .init(19.5, -8.25), radius: 4.88, height: 3.65),
    .init(center: .init(0, -12.4), radius: 4.02, height: 4.88),
    // Toasted custard on the west route, soda and mint on the east.
    .init(center: .init(-15.05, 5.92), radius: 1.24, height: 0.86, candy: .pudding),
    .init(center: .init(15.57, 5.47), radius: 1.20, height: 1.02, candy: .jelly(0x3cc5ff)),
    .init(center: .init(-22.55, -0.15), radius: 1.44, height: 2.36, candy: .macaron(0xff83a6)),
    .init(center: .init(-21.63, -3.05), radius: 1.20, height: 3.02, candy: .slime(0x61e6a2)),
    .init(center: .init(22.06, -0.14), radius: 1.25, height: 2.41, candy: .foam),
    .init(center: .init(21.55, -3.11), radius: 1.23, height: 3.03, candy: .jelly(0x3cc5ff)),
    .init(center: .init(-13.85, -6.29), radius: 1.22, height: 3.02, candy: .wax),
    .init(center: .init(14.15, -6.17), radius: 1.20, height: 2.8, candy: .pudding),
    .init(center: .init(0, -7.91), radius: 1.16, height: 4.29, candy: .jelly(0x3cc5ff)),
    .init(center: .init(0, -17.18), radius: 1.27, height: 5.53, candy: .pudding),
    // Sloping shortcuts from both inner orchards to the windmill path.
    .init(center: .init(-6.8, -9.45), radius: 1.2, height: 3.35, candy: .jelly(0xff9960)),
    .init(center: .init(-4.56, -11.8), radius: 1.25, height: 4.1, candy: .foam),
    .init(center: .init(7.31, -9.44), radius: 1.26, height: 2.97, candy: .slime(0x61e6a2)),
    .init(center: .init(4.72, -11.5), radius: 1.22, height: 3.93, candy: .wax),
  ]
  let dropSpots = [8, 16, 18, 17, 19]
  let mapCenter = GroundPoint(0, -9.4)
  let mapScale: CGFloat = 1.37
  var arena: IslandSurface { surfaces[6] }
  var kingStart: GroundPoint { finish + GroundPoint(0, 0.4) }
  let root = SCNNode()
  let library = FootingLibrary()
  var soft = [Int: SCNNode]()
  var drops = [SCNNode]()
  var solids = [(center: GroundPoint, radius: Float, top: Float)]()
  private let wheel = SCNNode()
  private let lock = SCNNode()
  private let backdrop = SCNNode()
  private let horizon = SCNNode()
  private var land = [Int: SCNNode]()
  private var scenery = [(SCNNode, Float)]()
  private var materials = [Int: SCNMaterial]()
  private var treeModels = [Int: SCNNode]()

  init() {
    root.addChildNode(backdrop)
    for (index, s) in surfaces.enumerated() {
      if let style = s.candy {
        let pad = library.model(style, occupied: true)
        pad.simdPosition = s.center.at(s.height - 0.56)
        root.addChildNode(pad)
        soft[index] = pad
      } else if s.bridge {
        bridge(s)
      } else {
        plateau(s, index)
      }
    }
    landscape()
    windmill()
    for (i, key) in dropSpots.enumerated() {
      let s = surfaces[key]
      let drop = makeDrop()
      drop.simdPosition = s.center.at(s.height + 1.08)
      root.addChildNode(drop)
      drop.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 2.8)))
      let lift = SCNAction.moveBy(x: 0, y: 0.20, z: 0, duration: 0.72 + Double(i) * 0.04)
      lift.timingMode = .easeInEaseOut
      drop.runAction(.repeatForever(.sequence([lift, lift.reversed()])))
      drops.append(drop)
    }
  }

  @discardableResult private func part(
    _ parent: SCNNode, _ geometry: SCNGeometry, _ color: Int, _ p: SIMD3<Float>
  ) -> SCNNode {
    if materials[color] == nil {
      let m = SCNMaterial()
      m.diffuse.contents = tint(color)
      m.specular.contents = UIColor(white: 0.16, alpha: 1)
      materials[color] = m
    }
    geometry.materials = [materials[color]!]
    let n = SCNNode(geometry: geometry)
    n.simdPosition = p
    parent.addChildNode(n)
    return n
  }

  @discardableResult private func ball(
    _ parent: SCNNode, _ color: Int, _ p: SIMD3<Float>, _ size: SIMD3<Float>
  ) -> SCNNode {
    let sphere = SCNSphere(radius: 1)
    sphere.segmentCount = 14
    let n = part(parent, sphere, color, p)
    n.simdScale = size
    return n
  }

  @discardableResult private func cylinder(
    _ parent: SCNNode, _ color: Int, _ r: Float, _ h: Float, _ p: SIMD3<Float>
  ) -> SCNNode {
    let geo = SCNCylinder(radius: CGFloat(r), height: CGFloat(h))
    geo.radialSegmentCount = r > 2 ? 56 : 18
    return part(parent, geo, color, p)
  }

  private func box(
    _ parent: SCNNode, _ color: Int, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ p: SIMD3<Float>
  ) {
    part(parent, SCNBox(width: w, height: h, length: d, chamferRadius: 0.055), color, p)
  }

  private func plateau(_ s: IslandSurface, _ index: Int) {
    let group = SCNNode()
    let r = s.radius
    let grass =
      [
        0: 0xb6df7a, 1: 0xffb764, 2: 0x68dcb9, 3: 0xffb9d3, 4: 0xff90ad, 5: 0x7fe0e3, 6: 0xffc876,
        16: 0xffcf77, 17: 0x88d7ff, 18: 0xf892ae, 19: 0xa998fb, 20: 0xffabac,
      ][index] ?? 0xffc895
    let cake = [0xe3a65d, 0xeab779, 0xd78959, 0xe89880][index % 4]
    let crumb = cylinder(
      group, cake, r - 0.065, s.height + 1.18, .init(0, -0.27 - (s.height + 1.18) / 2, 0))
    Bakery.sponge(crumb, radius: r - 0.065, height: s.height + 1.18)
    for j in 0..<Int(s.height + 1.35) {
      cylinder(group, 0xffe1a0, r - 0.05, 0.16, .init(0, -0.84 - Float(j), 0))
    }
    cylinder(group, 0xfff2c5, r - 0.02, 0.24, .init(0, -0.33, 0))
    Bakery.cake(on: group, radius: r, icing: grass, index: index)
    // A handful of narrow sugar sprinkles on the outer band of the icing.
    var flecks = Skin(.cream)
    let flavors = [0xff737e, 0x61c8cc, 0xffedb4, 0xfffcfa, 0xfaa546]
    for j in 0..<Int(r * 14) {
      let a = Float(j) * 2.39996
      let p = ring(r * (0.58 + 0.32 * abs(sin(7.11 * a))), 0.022, a)
      let dir = ring(0.084, 0, a * 3.38)
      let c = rgb(flavors[j % flavors.count])
      flecks.rings(8, rows: 7) { k, t in
        let v = Float(k) / 6 * Float.pi
        let axial = p - dir * cos(v)
        let normal = ring(0.031 * cos(t), 0.031 * sin(t), a * 3.38 + Float.pi / 2)
        return (axial + normal * sin(v), c)
      }
    }
    flecks.mount(on: group)
    // Tiny daisies in loose clumps keep the playable centre easy to read.
    for j in 0..<10 {
      let a = Float(j) * 2.39996
      let distance = r * (0.69 + 0.18 * cos(a * 6))
      let p = SIMD3<Float>(sin(a) * distance, 0.03, cos(a) * distance)
      for k in 0..<5 {
        let t = Float(k) * 1.2566
        let c = j % 3 == 0 ? 0xff7596 : 0xfffcee
        ball(group, c, p + SIMD3(0.096 * sin(t), 0, 0.096 * cos(t)), .init(0.074, 0.054, 0.074))
      }
      ball(group, 0xffc339, p + SIMD3(0, 0.04, 0), .init(0.074, 0.06, 0.074))
    }
    // Grass tufts and drops of vanilla icing.
    for i in 0..<14 {
      let a = Float(i) * 2.39996
      let edge = SIMD3<Float>(sin(a), 0, cos(a))
      let leaf = edge * (r * (0.76 + 0.12 * sin(a * 3.83)))
      for j in -1...1 {
        let size: Float = 0.115 + 0.037 * cos(8 * a + Float(j))
        let sprout = ball(
          group, index == 4 ? 0xe85f81 : 0x53b880, leaf + SIMD3(Float(j) * 0.08, size * 0.36, 0),
          .init(0.039, size, 0.056))
        sprout.eulerAngles.z = -Float(j) * 0.52
      }
      if index != 0 {
        let h = 0.21 + 0.17 * abs(sin(a * 7))
        ball(group, 0xfff2c5, edge * (r - 0.04) + SIMD3(0, -0.4, 0), .init(0.14, h, 0.14))
      }
    }
    let n = group.flattenedClone()
    n.simdPosition = s.center.at(s.height)
    land[index] = n
    root.addChildNode(n)
  }

  private func bridge(_ s: IslandSurface) {
    let path = SCNNode()
    for i in -5...5 {
      box(
        path, i % 2 == 0 ? 0xffcf88 : 0xe6a965, 0.353, 0.19, 2.2, .init(Float(i) * 0.37, -0.095, 0))
    }
    for side: Float in [-1, 1] {
      for x: Float in [-1.7, 0, 1.7] {
        cylinder(path, 0x9f643e, 0.10, 0.92, .init(x, 0.12, side * 1.05))
        ball(path, 0xffe7ae, .init(x, 0.62, side * 1.05), .init(repeating: 0.127))
      }
      box(path, 0xbf874b, 3.56, 0.10, 0.12, .init(0, 0.42, side * 1.05))
    }
    path.simdPosition = s.center.at(s.height)
    root.addChildNode(path)
  }

  private func tree(_ x: Float, _ z: Float, _ base: Float, _ color: Int) {
    let matcha = color == 0x64ba62 || color == 0x62bc75 || color == 0x7bcb60
    let flavor = matcha ? 0x64ba62 : color
    let tree: SCNNode
    if let original = treeModels[flavor] {
      tree = original.clone()
    } else {
      let group = SCNNode()
      Bakery.wafer(on: group)
      if matcha { Bakery.matcha(on: group) } else { Bakery.sundae(on: group, flavor: color) }
      tree = group.flattenedClone()
      treeModels[flavor] = tree
    }
    tree.simdPosition = .init(x, base, z)
    root.addChildNode(tree)
    let spot = SCNNode(geometry: SCNCylinder(radius: 0.93, height: 0.01))
    spot.geometry?.firstMaterial?.lightingModel = .constant
    spot.geometry?.firstMaterial?.diffuse.contents = tint(0x654c55)
    spot.opacity = 0.155
    spot.castsShadow = false
    spot.simdPosition = .init(x + 0.16, base + 0.009, z - 0.14)
    root.addChildNode(spot)
    solids.append((.init(x, z), 0.37, base + 3.65))
    scenery.append((tree, 1.5))
  }

  private func landscape() {
    // Larger than the far plane from anywhere on the map. An SCNFloor would
    // set up a reflection pass even when it reflects nothing.
    let sea = part(backdrop, SCNPlane(width: 600, height: 600), 0x58cde2, .init(0, -1.28, 0))
    sea.simdEulerAngles.x = -.pi / 2
    sea.castsShadow = false
    let distant = SCNNode()
    for i in 0..<122 {
      let t = Float(i) * 2.39996
      let r: Float = 5 + 32 * abs(sin(8 * t))
      ball(distant, 0xa6f4fa, .init(sin(t) * r, -1.276, cos(t) * r), .init(0.31, 0.01, 0.052))
    }
    for i in 0..<23 {
      let a = Float(i) * 2 * .pi / 23
      let r: Float = 44 + 5 * cos(5 * a)
      let cloud = SIMD3<Float>(sin(a) * r, 8 + 4 * sin(9 * a), cos(a) * r - 8)
      for j in -1...1 {
        let p = cloud + SIMD3(Float(j) * 1.36, j == 0 ? 0.52 : 0, 0)
        ball(distant, 0xffffff, p, .init(1.66, 1, 1.6))
      }
      ball(
        distant, i % 2 == 0 ? 0x6ecbb7 : 0x86d6bf, .init(cloud.x, -2, cloud.z),
        .init(4.4, 3.4 + 2 * cos(3 * a), 4.4))
    }
    let sky = distant.flattenedClone()
    sky.castsShadow = false
    horizon.addChildNode(sky)
    backdrop.addChildNode(horizon)
    for side: Float in [-1, 1] {
      tree(side * 4.2, 8.35, 0, 0x64ba62)
      tree(side * 2.76, 3.62, 0, 0x62bc75)
      tree(side * 4.86, finish.y - 4.25, arena.height, 0xff909c)
      tree(side * 2.6, -13.83, surfaces[20].height, 0xffaec1)
    }
    tree(-11.15, 6.2, 0.12, 0xffbf58)
    tree(-10.9, -3.3, 2.25, 0x7bcb60)
    tree(-8.14, -5.95, 2.25, 0xff879e)
    tree(11.8, 5.34, 0.26, 0x66c9a4)
    tree(10.9, -4.97, 1.84, 0x52bcae)
    for (i, color) in [(16, 0xffb248), (17, 0x83d9f1), (18, 0xff849d), (19, 0xba94ef)] {
      let site = surfaces[i]
      let side: Float = site.center.x < 0 ? -1 : 1
      for (dx, dz): (Float, Float) in [(3.12, 0.72), (1.9, -2.5), (-1.78, 2.75)] {
        tree(site.center.x + side * dx, site.center.y + dz, site.height, color)
      }
    }
    // A walk-through biscuit arch on the west peninsula.
    let arch = SCNNode()
    for side: Float in [-1, 1] {
      cylinder(arch, 0xd58644, 0.49, 2.34, .init(0, 1.17, side * 1.64))
      solids.append((.init(-7.55, 5.35 + side * 1.64), 0.62, 2.6))
    }
    for i in 0...12 {
      let a = Float(i) * .pi / 12
      let p = SIMD3<Float>(0, 2.25 + 1.64 * sin(a), 1.64 * cos(a))
      ball(arch, 0xd98643, p, .init(repeating: 0.54))
      ball(arch, i % 2 == 0 ? 0xff85a5 : 0xfff3cc, p + SIMD3(0.41, 0, 0), .init(repeating: 0.21))
    }
    let biscuit = arch.flattenedClone()
    biscuit.simdPosition = .init(-7.55, 0.12, 5.35)
    root.addChildNode(biscuit)
    scenery.append((biscuit, 1.15))

    // Round lollipops mark the two approaches to the summit.
    for side: Float in [-1, 1] {
      let post = SCNNode()
      cylinder(post, 0xffefd9, 0.072, 1.48, .init(0, 0.74, 0))
      ball(post, 0xff608a, .init(0, 1.63, 0), .init(0.46, 0.46, 0.15))
      for i in 0..<35 {
        let a = Float(i) * 0.39
        let r = 0.018 + Float(i) * 0.011
        ball(
          post, 0xfff5d8, .init(r * sin(a), 1.63 + r * cos(a), 0.139 - r * r * 0.46),
          .init(0.063, 0.063, 0.047))
      }
      let marker = post.flattenedClone()
      marker.simdPosition = .init(side * 1.95, 1.85, -1.82)
      root.addChildNode(marker)
      scenery.append((marker, 0.43))
    }

    // Paths fan out from the first spring.
    let crumbs = SCNNode()
    for i in -7...7 where abs(i) > 1 {
      ball(
        crumbs, 0xffe2a2, .init(Float(i) * 0.76, 0.004, 5.65 + 0.1 * cos(Float(i))),
        .init(0.29, 0.015, 0.36))
    }
    for i in 0..<4 {
      ball(crumbs, 0xffe2a2, .init(0, 0.008, 7.86 + Float(i) * 0.74), .init(0.47, 0.021, 0.26))
    }
    root.addChildNode(crumbs.flattenedClone())
  }

  private func windmill() {
    let mill = SCNNode()
    let tower = SCNCone(topRadius: 0.78, bottomRadius: 1.22, height: 3.65)
    part(mill, tower, 0xfff0d7, .init(0, 1.825, 0))
    part(
      mill, SCNCone(topRadius: 0.09, bottomRadius: 1.22, height: 1.54), 0xe65978, .init(0, 4.32, 0))
    cylinder(mill, 0xb95453, 1.07, 0.18, .init(0, 3.48, 0))
    Bakery.decorateTower(mill)
    let doorway = SCNNode()
    box(doorway, 0x8a493f, 0.84, 0.76, 0.135, .init(0, 0.423, 0))
    ball(doorway, 0x8a493f, .init(0, 0.793, 0), .init(0.42, 0.423, 0.074))
    for i in -1...1 {
      box(doorway, 0xbd6e48, 0.203, 0.82, 0.039, .init(Float(i) * 0.238, 0.477, 0.072))
    }
    ball(doorway, 0xffbe32, .init(0.231, 0.48, 0.121), .init(repeating: 0.068))
    for i in 0...8 {
      let a = Float(i) * Float.pi / 8
      ball(
        doorway, 0xffecd4, .init(0.439 * cos(a), 0.78 + 0.44 * sin(a), 0.067),
        .init(0.091, 0.103, 0.08))
    }
    doorway.simdPosition = .init(0, 0, 1.216)
    mill.addChildNode(doorway.flattenedClone())
    for side: Float in [-1, 1] {
      let window = SCNNode()
      ball(window, 0x84494c, .zero, .init(0.34, 0.34, 0.132))
      ball(window, 0xffc555, .init(0, 0, 0.05), .init(0.282, 0.282, 0.104))
      box(window, 0x9b5b42, 0.06, 0.57, 0.044, .init(0, 0, 0.16))
      box(window, 0x9b5b42, 0.57, 0.06, 0.044, .init(0, 0, 0.16))
      window.simdPosition = .init(side * 0.81, 1.91, 0.59)
      window.simdEulerAngles.y = side * 0.98
      mill.addChildNode(window)
    }
    for i in 0..<4 {
      let blade = SCNNode()
      box(blade, 0xac6543, 0.14, 2.2, 0.14, .init(0, 1.1, 0))
      box(blade, 0xfff6d4, 0.45, 1.46, 0.105, .init(0.18, 1.5, 0.03))
      box(blade, 0xf56379, 0.45, 0.28, 0.12, .init(0.18, 2.04, 0.038))
      for j in 0..<4 {
        box(blade, 0xffc285, 0.352, 0.036, 0.024, .init(0.208, 0.83 + Float(j) * 0.293, 0.09))
      }
      blade.eulerAngles.z = Float(i) * .pi / 2
      wheel.addChildNode(blade)
    }
    ball(wheel, 0xffc139, .init(0, 0, 0.15), .init(repeating: 0.285))
    wheel.position = SCNVector3(0, 3.23, 1.427)
    wheel.eulerAngles.z = 0.63
    mill.addChildNode(wheel)
    // The king's padlock sits over the axle until the crown breaks.
    let shackle = part(
      lock, SCNTorus(ringRadius: 0.285, pipeRadius: 0.072), 0xadbfd5, .init(0, 0.19, 0))
    shackle.simdEulerAngles.x = .pi / 2
    box(lock, 0x414366, 0.92, 0.65, 0.25, .init(0, -0.14, 0))
    box(lock, 0x625688, 0.81, 0.54, 0.044, .init(0, -0.14, 0.13))
    ball(lock, 0xffd953, .init(0, -0.075, 0.17), .init(0.11, 0.11, 0.04))
    box(lock, 0xffd953, 0.115, 0.2, 0.04, .init(0, -0.22, 0.17))
    lock.simdPosition = .init(0, 3.23, 1.94)
    mill.addChildNode(lock)
    mill.simdPosition = finish.at(arena.height) + SIMD3(0, 0, -4.91)
    root.addChildNode(mill)
    solids.append((finish + GroundPoint(0, -4.91), 1.12, arena.height + 5.25))
    scenery.append((mill, 1.42))
  }

  func setWindmillRunning(_ running: Bool) {
    wheel.removeAllActions()
    wheel.eulerAngles.z = 0.63
    lock.removeAllActions()
    lock.simdScale = .init(repeating: 1)
    if running {
      lock.runAction(.sequence([.scale(to: 1.35, duration: 0.12), .scale(to: 0, duration: 0.2)]))
      wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -2 * .pi, duration: 6)))
    }
  }

  private func makeDrop() -> SCNNode {
    let node = SCNNode()
    let orb = ball(node, 0xffb409, .zero, .init(0.34, 0.355, 0.34))
    orb.geometry?.firstMaterial?.emission.contents = tint(0x8e4304)
    part(
      node, SCNCone(topRadius: 0.018, bottomRadius: 0.307, height: 0.497), 0xffb409,
      .init(0, 0.394, 0))
    ball(node, 0xffffda, .init(-0.12, 0.14, 0.274), .init(0.074, 0.115, 0.052))
    for i in 0..<4 {
      let p = ringPoint(Float(i) * 1.5708)
      ball(node, 0xffec78, p, .init(0.045, 0.105, 0.045))
    }
    return node
  }

  private func ringPoint(_ angle: Float) -> SIMD3<Float> {
    .init(sin(angle) * 0.57, 0.24 * cos(angle), cos(angle) * 0.57)
  }

  func showOverview() {
    horizon.isHidden = true
    for (object, _) in scenery { object.opacity = 1 }
    for object in land.values { object.opacity = 1 }
    for object in soft.values { object.opacity = 1 }
  }

  func updateObstructions(from eye: SIMD3<Float>, to hero: SIMD3<Float>) {
    horizon.isHidden = false
    let line = eye - hero
    let length = simd_length_squared(line)
    for (node, r) in scenery {
      let center = node.simdPosition + SIMD3<Float>(0, 2, 0)
      let t = simd_dot(center - hero, line) / length
      let closest = hero + t * line - center
      node.opacity =
        t > 0 && t < 1 && abs(closest.y) < 2.4
          && simd_length(GroundPoint(closest.x, closest.z)) < r + 0.5 ? 0.18 : 1
    }
    // Fade foreground tiers and floating platforms without tilting the view.
    for (i, s) in surfaces.enumerated() {
      guard let node = land[i] ?? soft[i] else { continue }
      let bottom: Float = s.candy == nil ? -1.45 : s.height - 1.12
      let blocks = (1...20).contains { sample in
        let p = hero + line * (Float(sample) / 20)
        return p.y < s.height + 0.12 && p.y > bottom - 0.12
          && s.contains(.init(p.x, p.z), margin: 0.13)
      }
      node.opacity = blocks ? 0.16 : 1
    }
  }
}

extension CandyIsland {
  func replaceWax(_ key: Int, cracked: Bool) {
    soft[key]?.removeFromParentNode()
    let pad = library.model(.wax, occupied: true, cracked: cracked)
    pad.simdPosition = surfaces[key].center.at(surfaces[key].height - 0.56)
    root.addChildNode(pad)
    soft[key] = pad
  }
}
