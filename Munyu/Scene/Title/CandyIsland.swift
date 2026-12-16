import SceneKit

typealias GroundPoint = SIMD2<Float>

extension GroundPoint {
  func at(_ height: Float) -> SIMD3<Float> { SIMD3(x, height, y) }
}

struct IslandSurface {
  var center: GroundPoint
  let radius: Float
  var height: Float
  var candy: Footing? = nil
  var bridge: Bool = false
  /// A step of a hill or a road, without toppings to trip over.
  var plain: Bool = false

  func contains(_ p: GroundPoint, margin: Float = 0) -> Bool {
    let offset = p - center
    if bridge { return abs(offset.x) <= radius + margin && abs(offset.y) <= 1.1 + margin }
    return simd_length_squared(offset) <= (radius + margin) * (radius + margin)
  }
}

final class CandyIsland {
  // The same layout drives rendering, collisions, checkpoints and the compass.
  let stage: Stage
  private(set) var surfaces: [IslandSurface]
  var spawn: GroundPoint { stage.spawn }
  var dropSpots: [Int] { stage.drops }
  private(set) var mapCenter = GroundPoint.zero
  private(set) var mapScale: CGFloat = 1
  /// Half the longer side of the map, which also sets the overview distance.
  private(set) var extent: Float = 1
  var arena: IslandSurface { surfaces[stage.summit] }
  var finish: GroundPoint { arena.center }
  var kingStart: GroundPoint { finish + GroundPoint(0, 0.4) }
  let root = SCNNode()
  let library = FootingLibrary()
  var soft = [Int: SCNNode]()
  var drops = [SCNNode]()
  var solids = [(center: GroundPoint, radius: Float, top: Float)]()
  let goalStar = SCNNode(), secretStar = SCNNode()
  private let wheel = SCNNode()
  private let lock = SCNNode()
  private let backdrop = SCNNode()
  private let horizon = SCNNode()
  private let flurry = SCNNode()
  /// Flowers and sprinkles, too small to see from far away.
  private var garnishes = [(node: SCNNode, surface: Int)]()
  private var land = [Int: SCNNode]()
  private var scenery = [(SCNNode, Float)]()
  private var materials = [Int: SCNMaterial]()
  private var treeModels = [Int: SCNNode]()

  init(_ stage: Stage) {
    self.stage = stage
    surfaces = stage.surfaces
    let low = surfaces.reduce(GroundPoint(repeating: .infinity)) { simd_min($0, $1.center - $1.radius) }
    let high = surfaces.reduce(-GroundPoint(repeating: .infinity)) { simd_max($0, $1.center + $1.radius) }
    mapCenter = (low + high) / 2
    // Every island must stay inside the round map.
    extent = surfaces.map { simd_distance($0.center, mapCenter) + $0.radius }.max() ?? 1
    mapScale = CGFloat(43 / extent)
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
    for path in stage.paths { trail(path) }
    if stage.id == .island { landmarks() }
    if stage.id == .hub { castle() }
    if stage.goal == .king { windmill() }
    for portal in stage.paintings { painting(portal) }
    if let key = stage.secret, !StarBook.has(.secret, stage.id) {
      addStar(secretStar, over: surfaces[key])
    }
    if stage.goal == .star {
      addStar(goalStar, over: arena)
      goalStar.isHidden = true
    }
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
    _ parent: SCNNode, _ color: Int, _ p: SIMD3<Float>, _ size: SIMD3<Float>, segments: Int = 14
  ) -> SCNNode {
    let sphere = SCNSphere(radius: 1)
    sphere.segmentCount = segments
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

  func depth(_ s: IslandSurface) -> Float {
    stage.floating ? min(2.2, s.height + 1.18) : s.height + 1.18
  }

  private func plateau(_ s: IslandSurface, _ index: Int) {
    let group = SCNNode()
    let r = s.radius
    let grass =
      stage.id == .island
      ? [
        0: 0xb6df7a, 1: 0xffc876, 2: 0x7fdcb8, 3: 0xffc0dc, 4: 0xff9fba, 5: 0x8fdcf0, 6: 0xffd98a,
      ][index] ?? [0xc9e88f, 0xffd58f, 0xffb9d3, 0x9fe3d6, 0xbfb0ff][Int(s.radius * 10) % 5] : stage.theme.icing[index % stage.theme.icing.count]
    let cake = stage.theme.cakes[index % stage.theme.cakes.count]
    let depth = depth(s)
    let crumb = cylinder(
      group, cake, r - 0.065, depth, .init(0, -0.27 - depth / 2, 0))
    Bakery.sponge(crumb, radius: r - 0.065, height: depth)
    for j in 0..<Int(depth + 0.17) {
      cylinder(group, 0xffe1a0, r - 0.05, 0.16, .init(0, -0.84 - Float(j), 0))
    }
    cylinder(group, 0xfff2c5, r - 0.02, 0.24, .init(0, -0.33, 0))
    Bakery.cake(on: group, radius: r, icing: grass, index: index, toppings: !s.plain)
    if !s.plain {
      let small = SCNNode()
      garnish(small, r, index)
      let crumbs = small.flattenedClone()
      crumbs.castsShadow = false
      crumbs.simdPosition = s.center.at(s.height)
      garnishes.append((crumbs, index))
      root.addChildNode(crumbs)
    }
    let n = group.flattenedClone()
    n.simdPosition = s.center.at(s.height)
    land[index] = n
    root.addChildNode(n)
  }

  private func garnish(_ group: SCNNode, _ r: Float, _ index: Int) {
    // Wide land needs more to look at, spread over its middle as well.
    let wide = max(1, r / 8)
    // A handful of narrow sugar sprinkles on the outer band of the icing.
    var flecks = Skin(.cream)
    let flavors = [0xff737e, 0x61c8cc, 0xffedb4, 0xfffcfa, 0xfaa546]
    for j in 0..<Int(r * 14 * wide) {
      let a = Float(j) * 2.39996
      let band = abs(sin(7.11 * a))
      let p = ring(r * (wide > 1 ? 0.08 + 0.84 * sqrt(band) : 0.58 + 0.32 * band), 0.022, a)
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
    for j in 0..<Int(10 * wide * wide) {
      let a = Float(j) * 2.39996
      let distance =
        r * (wide > 1 ? 0.1 + 0.8 * sqrt(abs(sin(a * 5.3))) : 0.69 + 0.18 * cos(a * 6))
      let p = SIMD3<Float>(sin(a) * distance, 0.03, cos(a) * distance)
      for k in 0..<5 {
        let t = Float(k) * 1.2566
        let c = j % 3 == 0 ? 0xff7596 : 0xfffcee
        ball(group, c, p + SIMD3(0.096 * sin(t), 0, 0.096 * cos(t)), .init(0.074, 0.054, 0.074), segments: 6)
      }
      ball(group, 0xffc339, p + SIMD3(0, 0.04, 0), .init(0.074, 0.06, 0.074), segments: 6)
    }
    // Grass tufts and drops of vanilla icing.
    for i in 0..<Int(14 * wide * wide) {
      let a = Float(i) * 2.39996
      let edge = SIMD3<Float>(sin(a), 0, cos(a))
      let leaf =
        edge * (r * (wide > 1 ? 0.12 + 0.8 * sqrt(abs(sin(a * 3.83))) : 0.76 + 0.12 * sin(a * 3.83)))
      for j in -1...1 {
        let size: Float = 0.115 + 0.037 * cos(8 * a + Float(j))
        let sprout = ball(
          group, index == 4 ? 0xe85f81 : 0x53b880, leaf + SIMD3(Float(j) * 0.08, size * 0.36, 0),
          .init(0.039, size, 0.056), segments: 6)
        sprout.eulerAngles.z = -Float(j) * 0.52
      }
      if index != 0 {
        let h = 0.21 + 0.17 * abs(sin(a * 7))
        ball(group, 0xfff2c5, edge * (r - 0.04) + SIMD3(0, -0.4, 0), .init(0.14, h, 0.14), segments: 8)
      }
    }
  }

  /// Height of the ground, not counting pads.
  private func ground(_ p: GroundPoint) -> Float {
    surfaces.filter { $0.candy == nil && $0.contains(p) }.map(\.height).max() ?? 0
  }

  // Biscuits laid in the icing, like stepping stones across a lawn.
  private func trail(_ points: [GroundPoint]) {
    let biscuits = SCNNode()
    for (a, b) in zip(points, points.dropFirst()) {
      let length = simd_distance(a, b)
      let angle = atan2(b.x - a.x, b.y - a.y)
      for i in 0...Int(length / 1.15) {
        let t = Float(i) * 1.15 / length
        let side = 0.16 * sin(Float(i) * 2.4)
        let p = a + (b - a) * t + GroundPoint(cos(angle), -sin(angle)) * side
        let crumb = ball(
          biscuits, i % 3 == 0 ? 0xf3c987 : 0xffe2a2, p.at(ground(p) + 0.006), .init(0.5, 0.03, 0.36), segments: 10)
        crumb.simdEulerAngles.y = angle
      }
    }
    biscuits.castsShadow = false
    root.addChildNode(biscuits.flattenedClone())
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
    let sea = part(backdrop, SCNPlane(width: 600, height: 600), stage.theme.sea, .init(0, -1.28, 0))
    sea.simdEulerAngles.x = -.pi / 2
    sea.castsShadow = false
    let distant = SCNNode()
    for i in 0..<122 {
      let t = Float(i) * 2.39996
      let r: Float = 5 + 32 * abs(sin(8 * t))
      ball(distant, stage.theme.foam, .init(sin(t) * r, -1.276, cos(t) * r), .init(0.31, 0.01, 0.052))
    }
    for i in 0..<23 {
      let a = Float(i) * 2 * .pi / 23
      let r: Float = max(44, extent + 16) + 5 * cos(5 * a)
      let cloud = SIMD3<Float>(sin(a) * r, 8 + 4 * sin(9 * a), cos(a) * r - 8)
        + SIMD3(mapCenter.x, 0, mapCenter.y + 9.4)
      for j in -1...1 {
        let p = cloud + SIMD3(Float(j) * 1.36, j == 0 ? 0.52 : 0, 0)
        ball(distant, stage.theme.cloud, p, .init(1.66, 1, 1.6))
      }
      ball(
        distant, stage.theme.hills[i % 2], .init(cloud.x, -2, cloud.z),
        .init(4.4, 3.4 + 2 * cos(3 * a), 4.4))
    }
    let sky = distant.flattenedClone()
    sky.castsShadow = false
    horizon.addChildNode(sky)
    backdrop.addChildNode(horizon)
    for t in stage.trees { tree(t.x, t.z, surfaces[t.surface].height, t.color) }
    weather()
  }

  // Set pieces of the windmill island.
  private func landmarks() {
    // A walk-through biscuit arch to the west meadow.
    let gate = GroundPoint(-20, -5), size: Float = 1.7
    let base = ground(gate)
    let arch = SCNNode()
    for side: Float in [-1, 1] {
      cylinder(arch, 0xd58644, 0.49, 2.34, .init(0, 1.17, side * 1.64))
      solids.append((gate + .init(0, side * 1.64 * size), 0.62 * size, base + 2.6 * size))
    }
    for i in 0...12 {
      let a = Float(i) * .pi / 12
      let p = SIMD3<Float>(0, 2.25 + 1.64 * sin(a), 1.64 * cos(a))
      ball(arch, 0xd98643, p, .init(repeating: 0.54))
      ball(arch, i % 2 == 0 ? 0xff85a5 : 0xfff3cc, p + SIMD3(0.41, 0, 0), .init(repeating: 0.21))
    }
    let biscuit = arch.flattenedClone()
    biscuit.simdPosition = gate.at(base)
    biscuit.simdScale = .init(repeating: size)
    root.addChildNode(biscuit)
    scenery.append((biscuit, 1.15 * size))

    // Round lollipops mark the foot of the mountain road.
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
      let p = GroundPoint(2.4 + side * 2.6, -26.6)
      marker.simdPosition = p.at(ground(p))
      marker.simdScale = .init(repeating: 1.5)
      root.addChildNode(marker)
      scenery.append((marker, 0.43))
    }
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
    for (node, _) in garnishes { node.isHidden = false }
    for object in soft.values { object.opacity = 1 }
  }

  /// Slides the moving platforms. Returns how far the given surface travelled.
  func advance(_ time: Float, carrying rider: Int?) -> SIMD3<Float> {
    var carried = SIMD3<Float>.zero
    for (key, mover) in stage.movers {
      let rest = stage.surfaces[key]
      let p = rest.center.at(rest.height) + mover.offset(time)
      if key == rider { carried = p - surfaces[key].center.at(surfaces[key].height) }
      surfaces[key].center = .init(p.x, p.z)
      surfaces[key].height = p.y
      soft[key]?.simdPosition = p - SIMD3(0, 0.56, 0)
    }
    return carried
  }

  func updateObstructions(from eye: SIMD3<Float>, to hero: SIMD3<Float>) {
    horizon.isHidden = false
    // The weather travels with the rider instead of covering the whole map.
    flurry.simdPosition.x = hero.x
    flurry.simdPosition.z = hero.z - 8
    if stage.theme.weather == .snow { flurry.simdPosition.y = hero.y + 16 }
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
    for (node, key) in garnishes {
      let s = surfaces[key]
      node.isHidden =
        simd_distance(s.center, .init(eye.x, eye.z)) - s.radius > 30 || land[key]?.opacity != 1
    }
    // Fade foreground tiers and floating platforms without tilting the view.
    for (i, s) in surfaces.enumerated() {
      guard let node = land[i] ?? soft[i] else { continue }
      let bottom: Float = s.candy == nil ? s.height - 0.27 - depth(s) : s.height - 1.12
      let blocks = (1...20).contains { sample in
        let p = hero + line * (Float(sample) / 20)
        return p.y < s.height + 0.12 && p.y > bottom - 0.12
          && s.contains(.init(p.x, p.z), margin: 0.13)
      }
      node.opacity = blocks ? 0.16 : 1
    }
  }
}

// MARK: Stars, paintings and the castle

extension CandyIsland {
  private func addStar(_ node: SCNNode, over s: IslandSurface) {
    let path = UIBezierPath()
    for i in 0..<10 {
      let r: CGFloat = i % 2 == 0 ? 0.62 : 0.33
      let a = CGFloat(i) * .pi / 5
      let p = CGPoint(x: r * sin(a), y: r * cos(a))
      if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.close()
    let shape = SCNShape(path: path, extrusionDepth: 0.26)
    shape.chamferRadius = 0.09
    shape.firstMaterial?.diffuse.contents = tint(0xffd23a)
    shape.firstMaterial?.emission.contents = tint(0x7a4b00)
    shape.firstMaterial?.specular.contents = UIColor.white
    node.addChildNode(SCNNode(geometry: shape))
    for side: Float in [-1, 1] {
      for front: Float in [-1, 1] {
        ball(node, 0x482539, .init(side * 0.12, 0.04, front * 0.14), .init(0.045, 0.1, 0.03))
      }
    }
    node.simdPosition = s.center.at(s.height + 1.25)
    root.addChildNode(node)
    node.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 2.4)))
    let lift = SCNAction.moveBy(x: 0, y: 0.18, z: 0, duration: 0.8)
    lift.timingMode = .easeInEaseOut
    node.runAction(.repeatForever(.sequence([lift, lift.reversed()])))
  }

  /// A framed sheet of jelly. Its plaque tells the name, the stars and the price.
  private func painting(_ portal: Painting) {
    let target = Stage.named(portal.stage)
    let open = StarBook.total() >= target.price
    let frame = SCNNode()
    let ring = part(frame, SCNTorus(ringRadius: 1.12, pipeRadius: 0.17), 0xffc94a, .init(0, 1.3, 0))
    ring.simdEulerAngles.x = .pi / 2
    for i in 0..<12 {
      let a = Float(i) * .pi / 6
      ball(
        frame, i % 2 == 0 ? 0xff85a5 : 0xfff3cc,
        .init(1.12 * sin(a), 1.3 + 1.12 * cos(a), 0.15), .init(repeating: 0.12))
    }
    let sheet = SCNCylinder(radius: 1.05, height: 0.1)
    sheet.firstMaterial?.diffuse.contents = tint(open ? target.theme.sky : 0x6d6880)
    sheet.firstMaterial?.emission.contents = tint(open ? target.theme.sea : 0x2a2738)
    sheet.firstMaterial?.emission.intensity = 0.45
    sheet.firstMaterial?.specular.contents = UIColor.white
    let jelly = SCNNode(geometry: sheet)
    jelly.simdPosition.y = 1.3
    jelly.simdEulerAngles.x = .pi / 2
    frame.addChildNode(jelly)
    if open {
      let swell = SCNAction.scale(to: 0.94, duration: 0.7)
      swell.timingMode = .easeInEaseOut
      let back = SCNAction.scale(to: 1, duration: 0.7)
      back.timingMode = .easeInEaseOut
      jelly.runAction(.repeatForever(.sequence([swell, back])))
    }
    let plaque = SCNPlane(width: 3.1, height: 0.93)
    plaque.firstMaterial?.lightingModel = .constant
    plaque.firstMaterial?.diffuse.contents = Self.plaque(
      target.name, open ? StarBook.row(portal.stage) : "★ \(target.price) で開く", open: open)
    let sign = SCNNode(geometry: plaque)
    sign.castsShadow = false
    sign.simdPosition.y = 3.2
    sign.constraints = [SCNBillboardConstraint()]
    frame.addChildNode(sign)
    let floor = surfaces.filter { $0.contains(portal.center) }.map(\.height).max() ?? 0
    frame.simdPosition = portal.center.at(floor)
    frame.simdEulerAngles.y = portal.angle
    root.addChildNode(frame)
  }

  private static func plaque(_ title: String, _ detail: String, open: Bool) -> UIImage {
    let size = CGSize(width: 400, height: 120)
    return UIGraphicsImageRenderer(size: size).image { _ in
      tint(open ? 0xfffaf0 : 0x4a4560).setFill()
      UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 34).fill()
      let style = NSMutableParagraphStyle()
      style.alignment = .center
      for (text, y, points, color) in [
        (title, 14.0, 36.0, open ? 0x413551 : 0xffffff), (detail, 62.0, 38.0, 0xf0a400),
      ] {
        (text as NSString).draw(
          in: CGRect(x: 8, y: y, width: 384, height: 52),
          withAttributes: [
            .font: UIFont.systemFont(ofSize: points, weight: .heavy),
            .foregroundColor: tint(color), .paragraphStyle: style,
          ])
      }
    }
  }

  // A strawberry shortcake castle behind the last painting.
  private func castle() {
    let keep = SCNNode()
    cylinder(keep, 0xfff0d7, 2.5, 3.6, .init(0, 1.8, 0))
    cylinder(keep, 0xff9db8, 2.62, 0.36, .init(0, 3.6, 0))
    cylinder(keep, 0xfff0d7, 1.6, 2, .init(0, 4.7, 0))
    cylinder(keep, 0xff9db8, 1.72, 0.3, .init(0, 5.7, 0))
    part(
      keep, SCNCone(topRadius: 0.05, bottomRadius: 1.75, height: 2.3), 0xe65978, .init(0, 6.95, 0))
    for i in 0..<14 {
      let a = Float(i) * 2 * .pi / 14
      ball(keep, 0xfffaf0, ring(2.5, 3.88, a), .init(0.3, 0.26, 0.3))
    }
    for side: Float in [-1, 1] {
      cylinder(keep, 0xffe3ea, 0.95, 4.6, .init(side * 3.1, 2.3, 0.5))
      cylinder(keep, 0xff9db8, 1.06, 0.28, .init(side * 3.1, 4.6, 0.5))
      part(
        keep, SCNCone(topRadius: 0.04, bottomRadius: 1.15, height: 1.9), 0xe65978,
        .init(side * 3.1, 5.65, 0.5))
      ball(keep, 0xffd24f, .init(side * 3.1, 6.7, 0.5), .init(repeating: 0.17))
      ball(keep, 0x84494c, .init(side * 3.1, 3.2, 1.4), .init(0.24, 0.36, 0.09))
      ball(keep, 0x84494c, .init(side * 0.75, 4.75, 1.5), .init(0.2, 0.32, 0.09))
    }
    let site = GroundPoint(0, -16.9)
    let model = keep.flattenedClone()
    model.simdPosition = site.at(surfaces[1].height)
    root.addChildNode(model)
    solids.append((site, 2.55, 9))
    for side: Float in [-1, 1] { solids.append((site + .init(side * 3.1, 0.5), 1, 9)) }
    // The grown-up star on the spire counts for the whole adventure.
    ball(root, 0xffd24f, site.at(surfaces[1].height + 8.2), .init(repeating: 0.24))
  }

  private func weather() {
    let dot = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { _ in
      UIColor.white.setFill()
      UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 14, height: 14)).fill()
    }
    switch stage.theme.weather {
    case .clear, .stars: break
    case .snow, .embers:
      let snow = stage.theme.weather == .snow
      let p = SCNParticleSystem()
      p.particleImage = dot
      p.particleColor = tint(snow ? 0xffffff : 0xffb45a)
      p.particleSize = snow ? 0.07 : 0.055
      p.particleSizeVariation = 0.03
      p.birthRate = snow ? 170 : 70
      p.particleLifeSpan = 9
      p.warmupDuration = 9
      p.particleVelocity = snow ? 1.9 : 1.1
      p.particleVelocityVariation = 0.5
      p.emittingDirection = SCNVector3(0.15, snow ? -1 : 1, 0.1)
      p.spreadingAngle = 14
      p.isLightingEnabled = false
      p.emitterShape = SCNBox(
        width: 54, height: 1, length: 54, chamferRadius: 0)
      p.birthLocation = .volume
      flurry.simdPosition = spawn.at(snow ? 18 : -1)
      flurry.addParticleSystem(p)
      backdrop.addChildNode(flurry)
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
