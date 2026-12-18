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
  let goalBerry = SCNNode(), secretBerry = SCNNode(), chiefBerry = SCNNode()
  /// Opens on the finish once the course is cleared, and leads back to the castle.
  let warp = SCNNode()
  private var wheel = SCNNode()
  private var lock = SCNNode()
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
    if stage.id == .island { windmill() }
    if stage.id == .night {
      let castle = ModelLibrary.load("Environment/Castle").flattenedClone()
      castle.simdPosition = (finish + GroundPoint(0, -13)).at(arena.height - 1.6)
      castle.simdScale = .init(repeating: 1.68)
      root.addChildNode(castle)
      scenery.append((castle, 6.1))
    }
    for portal in stage.paintings { painting(portal) }
    if let key = stage.secret, !BerryBook.has(.secret, stage.id) {
      addBerry(secretBerry, over: surfaces[key])
    }
    if stage.goal == .berry {
      addBerry(goalBerry, over: arena)
      goalBerry.isHidden = true
    }
    for (i, key) in dropSpots.enumerated() {
      let s = surfaces[key]
      let drop = marker(i)
      drop.simdPosition = s.center.at(s.height)
      if stage.id == .island || stage.id == .night {
        drop.simdPosition.y += 1.08
        drop.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 2.8)))
        let lift = SCNAction.moveBy(x: 0, y: 0.20, z: 0, duration: 0.72 + Double(i) * 0.04)
        lift.timingMode = .easeInEaseOut
        drop.runAction(.repeatForever(.sequence([lift, lift.reversed()])))
      }
      root.addChildNode(drop)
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

  func depth(_ s: IslandSurface) -> Float {
    stage.floating ? min(2.2, s.height + 1.18) : s.height + 1.18
  }

  private func plateau(_ s: IslandSurface, _ index: Int) {
    let group = SCNNode()
    let r = s.radius
    if let chief = stage.chief, chief.surface == index { markCourt(group, chief) }
    if stage.id != .hub && stage.id != .island {
      terrain(group, s, index)
      let patch = group.flattenedClone()
      if stage.id == .jelly && s.height > 1 {
        cascade(on: patch, surface: s, index: index)
      }
      patch.simdPosition = s.center.at(s.height)
      land[index] = patch
      root.addChildNode(patch)
      return
    }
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
        if stage.id == .ice {
          if i == 2 {
            for side: Float in [-1, 1] {
              let offset = GroundPoint(cos(angle), -sin(angle)) * side * 0.34
              let stripe = SCNBox(width: 0.81, height: 0.024, length: 0.19, chamferRadius: 0.01)
              let n = part(biscuits, stripe, 0x478ac9, (p + offset).at(ground(p + offset) + 0.014))
              n.simdEulerAngles.y = angle + side * 0.53
            }
          }
          continue
        }
        let crumb = ball(
          biscuits, i % 3 == 0 ? 0xf3c987 : 0xffe2a2, p.at(ground(p) + 0.006), .init(0.5, 0.03, 0.36), segments: 10)
        crumb.simdEulerAngles.y = angle
      }
    }
    biscuits.castsShadow = false
    root.addChildNode(biscuits.flattenedClone())
  }

  private func bridge(_ s: IslandSurface) {
    let path = ModelLibrary.load("Environment/Bridge")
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
      let group = landmark(color, matcha: matcha)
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
    if stage.id == .night { sea.simdPosition.y = -9 }
    let distant = SCNNode()
    for i in 0..<122 {
      let t = Float(i) * 2.39996
      let r = 5 + extent * abs(sin(8 * t))
      let p = mapCenter + GroundPoint(sin(t), cos(t)) * r
      let star = stage.id == .night
      ball(distant, stage.theme.foam, p.at(star ? -3 + sin(t) : -1.276),
           star ? .init(repeating: 0.082) : .init(0.31, 0.01, 0.052), segments: 8)
    }
    for i in 0..<23 {
      let a = Float(i) * 2 * .pi / 23
      let r: Float = max(44, extent + 16) + 5 * cos(5 * a)
      let cloud = SIMD3<Float>(sin(a) * r, 8 + 4 * sin(9 * a), cos(a) * r - 8)
        + SIMD3(mapCenter.x, 0, mapCenter.y + 9.4)
      skyline(distant, at: cloud, index: i)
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
    for side: Float in [-1, 1] {
      solids.append((gate + .init(0, side * 1.64 * size), 0.62 * size, base + 2.6 * size))
    }
    let biscuit = ModelLibrary.load("Environment/Gate")
    biscuit.simdPosition = gate.at(base)
    biscuit.simdScale = .init(repeating: size)
    root.addChildNode(biscuit)
    scenery.append((biscuit, 1.15 * size))

    // Round lollipops mark the foot of the mountain road.
    for side: Float in [-1, 1] {
      let marker = ModelLibrary.load("Environment/Lollipop")
      let p = GroundPoint(2.4 + side * 2.6, -26.6)
      marker.simdPosition = p.at(ground(p))
      marker.simdScale = .init(repeating: 1.5)
      root.addChildNode(marker)
      scenery.append((marker, 0.43))
    }
  }

  private func windmill() {
    let mill = ModelLibrary.load("Environment/Windmill")
    wheel = mill.modelPart("Wheel")
    wheel.eulerAngles.z = 0.63
    lock = mill.modelPart("Lock")
    mill.simdPosition = finish.at(arena.height) + SIMD3(0, 0, -4.91)
    root.addChildNode(mill)
    solids.append((finish + GroundPoint(0, -4.91), 1.12, arena.height + 5.25))
    scenery.append((mill, 1.42))
  }

  func setWindmillRunning(_ running: Bool) {
    guard stage.id == .island else { return }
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
    let node = ModelLibrary.load("Collectibles/Drop")
    node.modelPart("P_Root_Amber").localPaint()?.emission.contents = tint(0x8e4304)
    return node
  }

  func showOverview() {
    horizon.isHidden = true
    for (object, _) in scenery { object.opacity = 1 }
    for object in land.values { object.opacity = 1 }
    for (node, _) in garnishes { node.isHidden = false }
    for object in soft.values { object.opacity = 1 }
  }

  /// The ground as it will be at another moment, with the platforms moved on.
  func surfaces(at time: Float) -> [IslandSurface] {
    var later = surfaces
    for (key, mover) in stage.movers {
      let p = stage.surfaces[key].center.at(stage.surfaces[key].height) + mover.offset(time)
      later[key].center = .init(p.x, p.z)
      later[key].height = p.y
    }
    return later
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

// MARK: Berries, paintings and the castle

extension CandyIsland {
  func berryModel() -> SCNNode {
    let berry = ModelLibrary.load("Collectibles/MunyuBerry")
    berry.modelPart("P_Root_Berry").localPaint()?.emission.contents = tint(0x580c24)
    return berry
  }

  /// The berry squash and spring also mark rewards earned away from a pickup.
  func celebrateBerry(at point: Point) {
    let berry = berryModel()
    berry.simdPosition = point
    root.addChildNode(berry)
    let pop = SCNAction.customAction(duration: 0.82) { node, elapsed in
      let t = Float(elapsed) / 0.82
      let stretch = 1 - 0.56 * exp(-6 * t) * cos(15 * t)
      let size = min(1, (1 - t) * 4)
      node.simdScale = Point(1 / sqrt(stretch), stretch, 1 / sqrt(stretch)) * size
      node.simdPosition.y = point.y + 1.22 * sin(2.35 * t)
      node.simdEulerAngles.y = 2 * .pi * t
    }
    berry.runAction(.sequence([pop, .removeFromParentNode()]))
  }

  private func addBerry(_ node: SCNNode, over s: IslandSurface) {
    addBerry(node, at: s.center.at(s.height + 1.25))
  }

  /// Puts the hidden berry back for a fresh run, unless it is already there.
  func restoreSecretBerry() {
    guard let key = stage.secret, secretBerry.parent == nil else { return }
    secretBerry.removeAllActions()
    for child in secretBerry.childNodes { child.removeFromParentNode() }
    addBerry(secretBerry, over: surfaces[key])
  }

  /// The chief's berry springs out where it fell, then waits to be picked up.
  func dropBerry(_ node: SCNNode, at point: Point) {
    node.removeAllActions()
    for child in node.childNodes { child.removeFromParentNode() }
    addBerry(node, at: point)
    node.simdScale = .init(repeating: 0.01)
    node.runAction(.scale(to: 1, duration: 0.35))
  }

  private func addBerry(_ node: SCNNode, at point: Point) {
    let berry = berryModel()
    node.addChildNode(berry)
    node.simdPosition = point
    root.addChildNode(node)
    node.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 4.8)))
    let squeeze = SCNAction.customAction(duration: 1.6) { model, elapsed in
      let stretch = 1 - 0.1 * cos(Float(elapsed) * 2 * .pi / 1.6)
      model.simdScale = Point(1 / sqrt(stretch), stretch, 1 / sqrt(stretch))
    }
    berry.runAction(.repeatForever(squeeze))
    let lift = SCNAction.moveBy(x: 0, y: 0.18, z: 0, duration: 0.8)
    lift.timingMode = .easeInEaseOut
    node.runAction(.repeatForever(.sequence([lift, lift.reversed()])))
  }

  /// A framed sheet of jelly. Its plaque tells the name, the berries and the price.
  private func painting(_ portal: Painting) {
    let target = Stage.named(portal.stage)
    let open = BerryBook.total() >= target.price
    let frame = ModelLibrary.load("Environment/Portal")
    let jelly = frame.modelPart("Sheet")
    let sheet = jelly.modelPart("P_Sheet_Jelly").localPaint()
    sheet?.diffuse.contents = tint(open ? target.theme.sky : 0x6d6880)
    sheet?.emission.contents = tint(open ? target.theme.sea : 0x2a2738)
    sheet?.emission.intensity = 0.45
    sheet?.specular.contents = UIColor.white
    let face = SCNPlane(width: 2.04, height: 2.04)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let art = UIGraphicsImageRenderer(size: CGSize(width: 384, height: 384), format: format)
    face.firstMaterial?.lightingModel = .constant
    face.firstMaterial?.diffuse.contents = art.image { target.drawCourse(in: $0.cgContext, diameter: 384) }
    let map = SCNNode(geometry: face)
    map.simdPosition.z = 0.058
    map.opacity = open ? 1 : 0.42
    map.castsShadow = false
    jelly.addChildNode(map)
    if open {
      let swell = SCNAction.scale(to: 0.94, duration: 0.7)
      swell.timingMode = .easeInEaseOut
      let back = SCNAction.scale(to: 1, duration: 0.7)
      back.timingMode = .easeInEaseOut
      jelly.runAction(.repeatForever(.sequence([swell, back])))
      jelly.addChildNode(Self.mist(around: jelly, colour: target.theme.sky))
    }
    let plaque = SCNPlane(width: 3.1, height: 0.93)
    plaque.firstMaterial?.lightingModel = .constant
    plaque.firstMaterial?.diffuse.contents = Self.plaque(
      target.name, open ? BerryBook.row(portal.stage) : "むにゅの実 \(target.price)個", open: open)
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

  /// A haze that wells up around the rim of an open painting and drifts away,
  /// tinted with the sky of the course behind it.
  private static func mist(around sheet: SCNNode, colour: Int) -> SCNNode {
    let (low, high) = sheet.boundingBox
    let size = simd_float3(high) - simd_float3(low)
    // The sheet stands upright, facing +Z; its rim is the larger of width and height.
    let radius = CGFloat(max(size.x, size.y)) * 0.5
    // Born just outside the frame, so the map inside stays readable.
    let ring = SCNTorus(ringRadius: radius * 1.22, pipeRadius: radius * 0.07)
    let haze = SCNParticleSystem()
    haze.emitterShape = ring
    haze.birthLocation = .volume
    haze.birthRate = 75
    haze.particleLifeSpan = 1.7
    haze.particleLifeSpanVariation = 0.4
    haze.particleImage = puff
    // Paler than the course's sky, so it stands out against the sea and the sky here.
    haze.particleColor = tint(colour).mixed(with: .white, by: 0.45)
    haze.particleColorVariation = SCNVector4(0.05, 0.15, 0.2, 0)
    haze.particleSize = radius * 0.34
    haze.particleSizeVariation = radius * 0.1
    haze.particleVelocity = 0.16
    haze.particleVelocityVariation = 0.1
    haze.spreadingAngle = 180
    haze.acceleration = SCNVector3(0, 0.32, 0)
    haze.particleAngleVariation = 180
    haze.particleAngularVelocity = 40
    haze.particleAngularVelocityVariation = 60
    haze.blendMode = .alpha
    haze.isLightingEnabled = false
    haze.isAffectedByGravity = false
    // Swell as it rises, and fade in and out instead of popping.
    let grow = SCNParticlePropertyController(
      animation: Self.keyframes([0.6, 1.3, 1.9], at: [0, 0.5, 1]))
    let fade = SCNParticlePropertyController(
      animation: Self.keyframes([0, 0.7, 0.5, 0], at: [0, 0.2, 0.6, 1]))
    haze.propertyControllers = [.size: grow, .opacity: fade]
    let node = SCNNode()
    // A torus lies flat; stand it up in the plane of the sheet.
    node.simdEulerAngles.x = .pi / 2
    node.simdPosition = (simd_float3(high) + simd_float3(low)) / 2
    node.addParticleSystem(haze)
    node.castsShadow = false
    return node
  }

  private static func keyframes(_ values: [Double], at times: [Double]) -> CAKeyframeAnimation {
    let animation = CAKeyframeAnimation()
    animation.values = values
    animation.keyTimes = times.map { NSNumber(value: $0) }
    return animation
  }

  /// A soft, round puff, transparent at the edge.
  private static let puff: UIImage = {
    let size = CGSize(width: 64, height: 64)
    return UIGraphicsImageRenderer(size: size).image { context in
      let colours = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.45).cgColor,
                     UIColor.white.withAlphaComponent(0).cgColor] as CFArray
      guard let glow = CGGradient(colorsSpace: nil, colors: colours, locations: [0, 0.45, 1])
      else { return }
      context.cgContext.drawRadialGradient(
        glow, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
        endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
    }
  }()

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
    let keep = ModelLibrary.load("Environment/Castle")
    let site = GroundPoint(0, -16.9)
    let model = keep.flattenedClone()
    model.simdPosition = site.at(surfaces[1].height)
    root.addChildNode(model)
    solids.append((site, 2.55, 9))
    for side: Float in [-1, 1] { solids.append((site + .init(side * 3.1, 0.5), 1, 9)) }
    let finial = berryModel()
    finial.simdPosition = site.at(surfaces[1].height + 8.31)
    finial.simdScale = .init(repeating: 0.64)
    root.addChildNode(finial)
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

// MARK: Course terrain and objective markers

extension CandyIsland {
  @discardableResult private func hoop(
    _ parent: SCNNode, _ color: Int, radius: Float, tube: Float, at p: Point
  ) -> SCNNode {
    let ring = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: CGFloat(tube))
    ring.ringSegmentCount = radius > 3 ? 64 : 36
    ring.pipeSegmentCount = 8
    return part(parent, ring, color, p)
  }

  /// The same gold rim as the radar icon. Keep the pattern flat so it cannot block a jump.
  private func markCourt(_ group: SCNNode, _ chief: Chief) {
    let radius = chief.roam + 1.35
    hoop(group, 0xffca55, radius: radius, tube: 0.055, at: .init(0, 0.018, 0))
    for i in 0..<12 {
      let angle = Float(i) * .pi / 6
      let p = ring(radius, 0.065, angle)
      if stage.id == .island {
        for j in 0..<5 {
          let petal = ring(0.19, 0, Float(j) * 2 * .pi / 5)
          ball(group, i.isMultiple(of: 2) ? 0xfff5ef : 0xff99b9, p + petal,
               .init(0.15, 0.055, 0.15), segments: 8)
        }
        ball(group, 0xffbc30, p, .init(0.14, 0.085, 0.14), segments: 10)
      } else {
        let gem = SCNBox(width: 0.32, height: 0.07, length: 0.32, chamferRadius: 0.035)
        part(group, gem, i.isMultiple(of: 3) ? 0xab50eb : 0xffed92, p).simdEulerAngles.y = angle + .pi / 4
      }
    }
  }

  private func cascade(on patch: SCNNode, surface: IslandSurface, index: Int) {
    // Keep the moving highlights outside the flattened terrain mesh.
    let distance = surface.height + 0.8
    let angle: Float = index.isMultiple(of: 2) ? 0.56 : -0.56
    for i in -1...1 {
      let point = ring(surface.radius * 1.042, -0.46, angle + Float(i) * 0.198)
      let streak = ball(patch, 0xd7ffff, point, .init(0.07, 0.48, 0.07), segments: 8)
      streak.castsShadow = false
      let fall = SCNAction.moveBy(x: 0, y: -CGFloat(distance), z: 0, duration: Double(distance / 9))
      fall.timingMode = .easeIn
      let reset = SCNAction.move(to: SCNVector3(point), duration: 0)
      let delay = SCNAction.wait(duration: Double(i + 1) * 0.26)
      streak.runAction(.sequence([delay, .repeatForever(.sequence([fall, reset]))]))
    }
  }

  private func terrain(_ group: SCNNode, _ s: IslandSurface, _ index: Int) {
    let r = s.radius, depth = depth(s)
    let wall = stage.theme.cakes[index % stage.theme.cakes.count]
    let top = stage.theme.icing[index % stage.theme.icing.count]
    switch stage.id {
    case .jelly:
      cylinder(group, wall, r - 0.12, depth, .init(0, -depth / 2 - 0.1, 0))
      cylinder(group, top, r, 0.52, .init(0, -0.26, 0))
      hoop(group, 0xb3fffa, radius: r - 0.21, tube: 0.075, at: .init(0, -0.04, 0))
      // Run a curtain of syrup down the front of each reservoir.
      let angle: Float = index.isMultiple(of: 2) ? 0.56 : -0.56
      for i in -5...5 {
        let a = angle + Float(i) * 0.066
        let color = [0x4fd3ff, 0x7cf9ff, 0x54bffa][abs(i) % 3]
        let width = r * 0.042
        cylinder(group, color, width, depth, ring(r, -depth / 2 - 0.09, a))
        ball(group, color, ring(r, -0.09, a), .init(width, 0.145, width))
        ball(group, 0xd3fcff, ring(r + 0.3, -depth, a), .init(0.73, 0.57, 0.79))
      }
      for j in 0..<16 {
        let a = Float(j) * 2.39996
        let d: Float = 0.11 + 0.08 * sin(a)
        ball(group, 0xeefbff, ring(r * 0.83, -0.03, a), .init(d, 0.067, d), segments: 8)
      }
    case .ice:
      let face = cylinder(group, wall, r - 0.08, depth, .init(0, -depth / 2 - 0.1, 0))
      (face.geometry as? SCNCylinder)?.radialSegmentCount = 12
      cylinder(group, 0xf6ffff, r, 0.48, .init(0, -0.25, 0))
      cylinder(group, top, r - 0.35, 0.12, .init(0, -0.06, 0))
      for side: Float in [-1, 1] {
        for j in -2...2 {
          let a = side * (Float.pi / 2 + Float(j) * 0.16)
          ball(group, 0xf6ffff, ring(r - 0.16, -0.17, a), .init(0.52, 0.29, 0.54), segments: 10)
        }
      }
    case .chocolate:
      cylinder(group, wall, r - 0.07, depth, .init(0, -depth / 2 - 0.21, 0))
      cylinder(group, 0x4e251e, r, 0.38, .init(0, -0.21, 0))
      cylinder(group, top, r - 0.24, 0.1, .init(0, -0.05, 0))
      if !s.plain {
        let count = Int(2 * .pi * r / 1.35)
        for j in 0..<count {
          let a = Float(j) * 2 * .pi / Float(count)
          let tile = SCNBox(width: 1.21, height: 0.83, length: 0.34, chamferRadius: 0.095)
          part(group, tile, 0x713524, ring(r - 0.067, -0.446, a)).simdEulerAngles.y = a
        }
        hoop(group, 0xff9e41, radius: r - 0.05, tube: 0.085, at: .init(0, -0.95, 0))
      }
    case .night:
      ball(group, wall, .init(0, -1.14, 0), .init(r, 1.1, r), segments: 48)
      cylinder(group, top, r, 0.38, .init(0, -0.19, 0))
      hoop(group, 0xfce5a2, radius: r - 0.24, tube: 0.051, at: .init(0, -0.018, 0))
      hoop(group, 0xd8abff, radius: r + 0.57, tube: 0.066, at: .init(0, -1.18, 0))
      for j in 0..<16 {
        let a = Float(j) * .pi / 8
        ball(group, 0xfff4a9, ring(r - 0.64, 0, a), .init(0.114, 0.025, 0.114), segments: 8)
      }
    default: break
    }
  }

  private func marker(_ i: Int) -> SCNNode {
    let node = SCNNode()
    switch stage.id {
    case .ice:
      let flag = i.isMultiple(of: 2) ? 0xf73662 : 0x2159de
      for side: Float in [-1, 1] {
        let x = side * 2.35
        cylinder(node, flag, 0.077, 2.7, .init(x, 1.35, 0))
        for j in 0..<4 {
          cylinder(node, 0xffffff, 0.081, 0.19, .init(x, 0.28 + 0.45 * Float(j), 0))
        }
        ball(node, 0xffce31, .init(x, 2.74, 0), .init(repeating: 0.148))
        let cloth = SCNBox(width: 0.92, height: 0.59, length: 0.088, chamferRadius: 0.04)
        part(node, cloth, flag, .init(x + side * 0.48, 2.28, 0))
      }
      let line = SCNBox(width: 4.7, height: 0.025, length: 0.21, chamferRadius: 0.01)
      part(node, line, flag, .init(0, 0.018, 0))
    case .jelly, .chocolate:
      let color = stage.id == .jelly ? 0xff359d : 0xffcd39
      hoop(node, color, radius: 1.46, tube: 0.073, at: .init(0, 0.16, 0))
      for j in 0..<8 {
        let a = Float(j) * .pi / 4
        ball(node, 0xfffada, ring(1.46, 0.16, a), .init(repeating: 0.11))
      }
      let lift = SCNAction.moveBy(x: 0, y: 0.32, z: 0, duration: 0.84)
      lift.timingMode = .easeInEaseOut
      node.runAction(.repeatForever(.sequence([lift, lift.reversed()])))
    case .night:
      let dew = ModelLibrary.load("Collectibles/Drop")
      let paint = dew.modelPart("P_Root_Amber").localPaint()
      paint?.diffuse.contents = tint(0x86edff)
      paint?.emission.contents = tint(0x2277ae)
      node.addChildNode(dew)
      hoop(node, 0xb1f6ff, radius: 0.49, tube: 0.034, at: .zero).simdEulerAngles.z = 0.48
    default: return makeDrop()
    }
    return node
  }
}


extension CandyIsland {
  // The part of each landmark at ground level fits the existing trunk collider.
  private func landmark(_ color: Int, matcha: Bool) -> SCNNode {
    let group = SCNNode()
    switch stage.id {
    case .hub, .island:
      let tree = ModelLibrary.load(matcha ? "Environment/Matcha" : "Environment/Tree")
      if !matcha { tree.modelPart("P_Root_Tint").localPaint()?.diffuse.contents = tint(color) }
      return tree
    case .jelly:
      for j in 0..<5 {
        let a = Float(j) * 2.4
        let r: Float = j == 4 ? 0.81 : 0.43
        let p = ring(j == 4 ? 0 : 0.28, 0.37 + Float(j) * 0.65, a)
        ball(group, j.isMultiple(of: 2) ? color : 0x86cfff, p, .init(repeating: r), segments: 20)
        ball(group, 0xffffff, p + Point(-0.33, 0.52, 0.76) * r, .init(0.14, 0.11, 0.09))
      }
    case .ice:
      for i in -1...1 {
        let h: CGFloat = i == 0 ? 3.7 : 1.87
        let shard = SCNCone(topRadius: 0.025, bottomRadius: 0.42, height: h)
        shard.radialSegmentCount = 5
        let n = part(group, shard, i == 0 ? 0xc6ffff : 0x57acfa, .init(Float(i) * 0.4, Float(h) * 0.46, 0))
        n.simdEulerAngles.z = -Float(i) * 0.36
      }
    case .chocolate:
      cylinder(group, 0x5e281d, 0.38, 3.34, .init(0, 1.67, 0))
      for i in 0..<6 {
        let y = Float(i) * 0.52 + 0.39
        let band = hoop(group, color, radius: 0.371, tube: 0.077, at: .init(0, y, 0))
        band.simdEulerAngles.z = 0.34
      }
      ball(group, 0xffa343, .init(0, 3.29, 0), .init(0.38, 0.16, 0.38))
    case .night:
      cylinder(group, 0x7165ac, 0.15, 2.4, .init(0, 1.2, 0))
      ball(group, color, .init(0, 2.64, 0), .init(repeating: 0.76), segments: 22)
      hoop(group, 0xffeeba, radius: 1.07, tube: 0.105, at: .init(0, 2.64, 0))
        .simdEulerAngles.z = 0.41
    }
    return group
  }

  private func skyline(_ parent: SCNNode, at p: Point, index: Int) {
    let color = stage.theme.hills[index % 2]
    switch stage.id {
    case .ice, .chocolate:
      let ice = stage.id == .ice
      let h = 13 + 7 * cos(Float(index) * 3)
      let mountain = SCNCone(topRadius: ice ? 0.1 : 2.2, bottomRadius: 10, height: CGFloat(h))
      mountain.radialSegmentCount = 9
      part(parent, mountain, color, .init(p.x, h / 2 - 2, p.z))
      let cap = SCNCone(topRadius: ice ? 0 : 2.32, bottomRadius: ice ? 3.21 : 3.03,
                        height: CGFloat(h * (ice ? 0.33 : 0.12)))
      cap.radialSegmentCount = 9
      part(parent, cap, ice ? 0xffffff : 0xff7e26, .init(p.x, h * (ice ? 0.86 : 0.96) - 2, p.z))
    case .night:
      let size = 2.7 + 1.42 * sin(Float(index) * 7)
      ball(parent, index % 3 == 0 ? 0xffbf85 : color, p, .init(repeating: size), segments: 20)
      hoop(parent, stage.theme.icing[index % 4], radius: size * 1.46, tube: 0.17, at: p)
        .simdEulerAngles.z = sin(Float(index)) * 0.66
    case .jelly:
      for j in -1...1 {
        let size = 3 + 1.5 * cos(Float(j + index) * 3)
        ball(parent, j == 0 ? color : 0x9cbefa, p + Point(3 * Float(j), 0, 0),
             .init(size, size * 4.6, size), segments: 20)
      }
    default:
      for j in -1...1 {
        let center = p + Point(Float(j) * 1.36, j == 0 ? 0.52 : 0, 0)
        ball(parent, stage.theme.cloud, center, .init(1.66, 1, 1.6))
      }
      ball(parent, color, .init(p.x, -2, p.z), .init(4.4, 3.4 + 2 * cos(3 * Float(index)), 4.4))
    }
  }
}

// MARK: Hearts and the way home

extension CandyIsland {
  /// A heart candy that an enemy leaves behind. Picking it up restores a heart.
  func dropHeart(at point: Point) -> SCNNode {
    let path = UIBezierPath()
    path.move(to: CGPoint(x: 0, y: -0.3))
    path.addCurve(
      to: CGPoint(x: 0, y: 0.17), controlPoint1: CGPoint(x: -0.42, y: -0.02),
      controlPoint2: CGPoint(x: -0.2, y: 0.36))
    path.addCurve(
      to: CGPoint(x: 0, y: -0.3), controlPoint1: CGPoint(x: 0.2, y: 0.36),
      controlPoint2: CGPoint(x: 0.42, y: -0.02))
    path.flatness = 0.01
    let shape = SCNShape(path: path, extrusionDepth: 0.14)
    shape.chamferRadius = 0.04
    let candy = SCNMaterial()
    candy.diffuse.contents = tint(0xff4f7a)
    candy.emission.contents = tint(0x5a0a22)
    candy.specular.contents = UIColor.white
    candy.shininess = 0.7
    shape.materials = [candy]
    let heart = SCNNode()
    let model = SCNNode(geometry: shape)
    model.simdScale = .init(repeating: 1.5)
    heart.addChildNode(model)
    heart.simdPosition = point
    root.addChildNode(heart)
    // Hop out of the enemy, then bob and spin in place.
    let rise = SCNAction.moveBy(x: 0, y: 0.9, z: 0, duration: 0.22)
    rise.timingMode = .easeOut
    let settle = SCNAction.moveBy(x: 0, y: -0.5, z: 0, duration: 0.3)
    settle.timingMode = .easeIn
    let bob = SCNAction.moveBy(x: 0, y: 0.16, z: 0, duration: 0.7)
    bob.timingMode = .easeInEaseOut
    heart.runAction(
      .sequence([rise, settle, .repeatForever(.sequence([bob, bob.reversed()]))]))
    heart.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 2.2)))
    return heart
  }

  /// A swirling hole on the finish. Its texture turns and its rim pulses.
  func openWarp(at point: GroundPoint, height: Float) {
    guard warp.parent == nil else { return }
    let size = CGSize(width: 256, height: 256)
    let swirl = UIGraphicsImageRenderer(size: size).image { context in
      let c = context.cgContext
      let colours = [tint(0xffffff).cgColor, tint(0xb58cff).cgColor, tint(0x3a1f8c).cgColor] as CFArray
      if let glow = CGGradient(colorsSpace: nil, colors: colours, locations: [0, 0.35, 1]) {
        c.drawRadialGradient(
          glow, startCenter: CGPoint(x: 128, y: 128), startRadius: 0,
          endCenter: CGPoint(x: 128, y: 128), endRadius: 128, options: [])
      }
      // Spiral arms in light lilac and mint.
      for arm in 0..<4 {
        let arc = UIBezierPath()
        for step in 0...60 {
          let t = CGFloat(step) / 60
          let a = CGFloat(arm) * .pi / 2 + t * 3.2 * .pi
          let r = 6 + t * 118
          let p = CGPoint(x: 128 + r * cos(a), y: 128 + r * sin(a))
          if step == 0 { arc.move(to: p) } else { arc.addLine(to: p) }
        }
        arc.lineWidth = 12
        arc.lineCapStyle = .round
        (arm % 2 == 0 ? tint(0xe9d8ff) : tint(0x8ff5dc)).withAlphaComponent(0.85).setStroke()
        arc.stroke()
      }
    }
    let disc = SCNCylinder(radius: 1.25, height: 0.02)
    let face = SCNMaterial()
    face.diffuse.contents = swirl
    face.emission.contents = swirl
    face.lightingModel = .constant
    let edge = SCNMaterial()
    edge.diffuse.contents = UIColor.clear
    disc.materials = [edge, face, edge]
    let hole = SCNNode(geometry: disc)
    hole.castsShadow = false
    hole.runAction(.repeatForever(.rotateBy(x: 0, y: -2 * .pi, z: 0, duration: 1.6)))
    warp.addChildNode(hole)
    let rim = SCNNode(geometry: SCNTorus(ringRadius: 1.3, pipeRadius: 0.09))
    rim.geometry?.firstMaterial?.diffuse.contents = tint(0xffe27a)
    rim.geometry?.firstMaterial?.emission.contents = tint(0xc98a00)
    rim.castsShadow = false
    let swell = SCNAction.customAction(duration: 1.2) { node, elapsed in
      let s = 1 + 0.06 * sin(Float(elapsed) / 1.2 * 2 * .pi)
      node.simdScale = .init(s, 1, s)
    }
    rim.runAction(.repeatForever(swell))
    warp.addChildNode(rim)
    // Sparkles rise out of the hole.
    for i in 0..<10 {
      let spark = SCNNode(geometry: SCNSphere(radius: 0.06))
      spark.geometry?.firstMaterial?.lightingModel = .constant
      spark.geometry?.firstMaterial?.diffuse.contents = tint(i % 2 == 0 ? 0xfff3a8 : 0xd6c2ff)
      spark.castsShadow = false
      let a = Float(i) * 2.39996, r = 0.3 + Float(i % 4) * 0.22
      let rise = SCNAction.customAction(duration: 1.6) { node, elapsed in
        let t = Float(elapsed) / 1.6
        node.simdPosition = .init(r * cos(a + t * 3), 0.1 + 2.2 * t, r * sin(a + t * 3))
        node.opacity = CGFloat(1 - t)
      }
      spark.runAction(.sequence([.wait(duration: Double(i) * 0.16), .repeatForever(rise)]))
      warp.addChildNode(spark)
    }
    warp.simdPosition = point.at(height + 0.03)
    warp.simdScale = .init(repeating: 0.01)
    root.addChildNode(warp)
    let open = SCNAction.scale(to: 1, duration: 0.6)
    open.timingMode = .easeOut
    warp.runAction(open)
  }
}

private extension UIColor {
  func mixed(with other: UIColor, by amount: CGFloat) -> UIColor {
    var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    return UIColor(
      red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
      blue: b1 + (b2 - b1) * amount, alpha: a1 + (a2 - a1) * amount)
  }
}
