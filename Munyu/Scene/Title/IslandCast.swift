import SceneKit

// The local origin is the rubber tip of the pogo stick. All actors face +Z.
extension SCNNode {
  @discardableResult
  fileprivate func part(_ geometry: SCNGeometry, _ color: Int, _ p: SIMD3<Float>) -> SCNNode {
    let node = SCNNode(geometry: geometry)
    let paint = SCNMaterial()
    paint.diffuse.contents = tint(color)
    paint.specular.contents = tint(0x414047)
    geometry.materials = [paint]
    node.simdPosition = p
    addChildNode(node)
    return node
  }

  @discardableResult
  fileprivate func oval(_ color: Int, _ p: SIMD3<Float>, _ size: SIMD3<Float>) -> SCNNode {
    let shape = SCNSphere(radius: 1)
    shape.segmentCount = size.x > 0.36 ? 32 : 16
    let node = part(shape, color, p)
    node.simdScale = size
    return node
  }

  fileprivate func cylinder(_ color: Int, from a: SIMD3<Float>, to b: SIMD3<Float>, radius: CGFloat)
  {
    let delta = b - a
    let shape = SCNCylinder(radius: radius, height: CGFloat(simd_length(delta)))
    shape.radialSegmentCount = 12
    let node = part(shape, color, (a + b) / 2)
    node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(delta))
  }
}

final class PogoRider {
  let node = SCNNode()
  private let rider = SCNNode(), head = SCNNode(), coil = SCNNode()
  private var ears = [SCNNode](), eyes = [SCNNode]()
  private let cream = 0xfff8e8, coral = 0xee375b, cocoa = 0x482539, mint = 0x24bdac

  init() {
    node.addChildNode(rider)
    rider.addChildNode(head)
    makeFace()
    makePogo()
    pose(compression: 0, speed: 0, time: 0)
  }

  private func makeFace() {
    head.simdPosition = .init(0, 0.93, -0.105)
    Bakery.hood(on: head)
    head.oval(0xffbbc0, .init(0, -0.025, 0.31), .init(0.595, 0.478, 0.352))
    Bakery.mallow(on: head, face: true)
    for side: Float in [-1, 1] {
      let ear = SCNNode()
      ear.simdPosition = .init(side * 0.315, 0.407, -0.04)
      ear.oval(cream, .init(0, 0.221, 0), .init(0.139, 0.322, 0.118))
      ear.oval(0xff9faa, .init(0, 0.262, 0.078), .init(0.076, 0.215, 0.046))
      head.addChildNode(ear)
      ears.append(ear)
      let eye = SCNNode()
      eye.simdPosition = .init(side * 0.222, 0.015, 0.682)
      eye.oval(cocoa, .zero, .init(0.067, 0.092, 0.037))
      eye.oval(0xffffff, .init(-0.013, 0.03, 0.033), .init(repeating: 0.021))
      head.addChildNode(eye)
      eyes.append(eye)
      eye.oval(0xffd3bb, .init(0.02, -0.041, 0.03), .init(repeating: 0.01))
      head.oval(cocoa, .init(side * 0.033, -0.091, 0.702), .init(0.044, 0.014, 0.012))
        .simdEulerAngles.z = side * 0.38
    }
    head.oval(0x479e54, .init(0, 0.612, 0), .init(0.043, 0.122, 0.04))
      .simdEulerAngles.z = -0.25
    head.oval(0xcc6171, .init(0, -0.046, 0.709), .init(0.038, 0.026, 0.021))
    // A daisy pinned to one side of the strawberry hood.
    for i in 0..<5 {
      let a = Float(i) * 2 * .pi / 5
      head.oval(
        0xfffbea, .init(0.411 + 0.087 * sin(a), 0.32 + 0.087 * cos(a), 0.456),
        .init(repeating: 0.065))
    }
    head.oval(0xffb530, .init(0.411, 0.32, 0.512), .init(repeating: 0.064))
  }

  private func makePogo() {
    node.oval(0x34506a, .init(0, 0.083, 0), .init(0.18, 0.093, 0.18))
    node.cylinder(mint, from: .init(0, 0.085, 0), to: .init(0, 0.177, 0), radius: 0.154)
    node.addChildNode(coil)
    coil.simdPosition.y = 0.147
    coil.cylinder(0x536b86, from: .zero, to: .init(0, 1, 0), radius: 0.052)
    // A helical steel spring. Build at its resting length, then shorten the
    // whole assembly with the plunger when the player presses or lands.
    let spring = SCNNode()
    var last = SIMD3<Float>(0.12, 0, 0)
    for i in 1...48 {
      let t = Float(i) / 48
      let a = 6 * Float.pi * t
      let p = SIMD3<Float>(0.12 * cos(a), 0.36 * t, 0.12 * sin(a))
      spring.cylinder(0xffbd34, from: last, to: p, radius: 0.028)
      last = p
    }
    let helix = spring.flattenedClone()
    Bakery.metal(helix, gold: true)
    helix.simdScale.y = 1 / 0.36
    coil.addChildNode(helix)
    rider.part(SCNBox(width: 0.85, height: 0.103, length: 0.26, chamferRadius: 0.049), mint, .zero)
    Bakery.mallow(on: rider, face: false)
    rider.oval(mint, .init(0, 0.502, -0.134), .init(0.403, 0.113, 0.361))
    rider.oval(0x179883, .init(0.216, 0.36, -0.415), .init(0.077, 0.213, 0.074)).simdEulerAngles.z =
      0.61
    rider.oval(cream, .init(0, 0.221, -0.422), .init(repeating: 0.132))
    rider.cylinder(0xffad27, from: .init(0, 0, 0), to: .init(0, 0.421, 0.382), radius: 0.065)
    rider.cylinder(
      mint, from: .init(-0.48, 0.421, 0.382), to: .init(0.48, 0.421, 0.382), radius: 0.055)
    for side: Float in [-1, 1] {
      rider.oval(coral, .init(side * 0.499, 0.421, 0.382), .init(0.05, 0.076, 0.077))
      rider.oval(cream, .init(side * 0.294, 0.41, 0.213), .init(0.101, 0.107, 0.23))
      rider.oval(cream, .init(side * 0.294, 0.409, 0.383), .init(repeating: 0.116))
      rider.oval(0xffb849, .init(side * 0.244, 0.139, 0.013), .init(0.151, 0.114, 0.204))
    }
  }

  func tumble() {
    // Animate the rider locally so the level camera stays steady.
    node.runAction(
      .customAction(duration: 0.6) { actor, elapsed in
        let t = min(1, Float(elapsed) / 0.6)
        actor.simdPosition = .init(0.84 * t, 3.1 * t - 3.2 * t * t, 0)
        actor.simdEulerAngles.z = -1.4 * t
        actor.opacity = CGFloat(min(1, (1 - t) * 3))
      })
  }

  func reset() {
    node.removeAllActions()
    node.simdPosition = .zero
    node.simdEulerAngles = .zero
    node.opacity = 1
  }

  func pose(compression: Float, speed: Float, time: Float) {
    let amount = min(1, max(-0.28, compression))
    let length = 0.36 - amount * 0.263
    coil.simdScale.y = length
    rider.simdPosition.y = 0.147 + length
    let stretch = 1 - amount * 0.32
    rider.simdScale = .init(1 / sqrt(stretch), stretch, 1 / sqrt(stretch))
    head.simdEulerAngles.x = -0.115 + min(0.23, max(-0.24, speed * 0.021)) + 0.028 * sin(time * 3)
    let blink = min(1, abs(time.truncatingRemainder(dividingBy: 3.7) - 2.7) * 15)
    for (i, ear) in ears.enumerated() {
      ear.simdEulerAngles.z =
        (i == 0 ? 1 : -1) * (0.32 + 0.67 * amount + 0.071 * sin(time * 5 + Float(i)))
      ear.simdEulerAngles.x = -0.12 - speed * 0.028
      eyes[i].simdScale.y = max(0.08, blink * (1 - 0.84 * max(0, amount)))
    }
  }
}

// Rigid plates and a lit top distinguish the clockwork guards from the
// soft platforms. Both the patrol and boss use the actual lid for contact.
final class IronGuard {
  let node = SCNNode()
  private let body = SCNNode()
  private let pivot = SCNNode()
  private let lane = SCNNode(), streaks = SCNNode()
  private var fists = [SCNNode]()
  private var yaw: Float = 0
  private var telegraphDuration: Float = 0.9
  private var rushDuration: Float = 0.56
  private var retreat = false
  private let center: GroundPoint
  private let path: GroundPoint
  private let offset: Float
  private let lid: SCNNode
  private let warning = SCNNode()
  private var plates = [SCNNode]()
  private(set) var position: GroundPoint
  private(set) var health: Int
  private(set) var cooldown: Float = 0
  let base: Float
  let king: Bool
  var defeated: Bool { health == 0 }
  var top: Float { base + (king ? 1.68 + body.simdPosition.y : 0.927) }
  var reach: Float { king ? 1.12 : 0.74 }
  private enum Motion { case rest, signal, rush, brake }
  private var motion = Motion.rest
  private var timer: Float = 1.35
  private var origin = GroundPoint.zero
  private var destination = GroundPoint.zero

  init(center: GroundPoint, path: GroundPoint, height: Float, phase: Float, king: Bool = false) {
    self.center = center
    self.path = path
    self.offset = phase
    self.position = center
    self.base = height
    self.king = king
    health = king ? 3 : 1
    node.addChildNode(pivot)
    pivot.addChildNode(body)
    let scale: Float = king ? 1.56 : 1
    body.simdScale = .init(repeating: scale)
    let shadow = node.oval(0x483457, .init(0, 0.016, 0), .init(0.64 * scale, 0.01, 0.52 * scale))
    shadow.opacity = 0.21
    let lidHeight: Float = king ? 0.99 : 0.84
    lid = body.part(
      SCNBox(width: 0.84, height: 0.1, length: 0.75, chamferRadius: 0.025),
      0xffce46, .init(0, lidHeight, 0))
    Bakery.metal(lid, gold: true)
    let inset = lid.part(SCNCylinder(radius: 0.282, height: 0.012), 0xb96818, .init(0, 0.051, 0))
    Bakery.metal(inset, gold: true)
    let key = lid.part(SCNCylinder(radius: 0.249, height: 0.031), 0xffd961, .init(0, 0.068, 0))
    Bakery.metal(key, gold: true)
    for side: Float in [-1, 1] {
      let chevron = lid.part(
        SCNBox(width: 0.167, height: 0.009, length: 0.054, chamferRadius: 0.004),
        0xfff6ca, .init(0.072 * side, 0.085, 0))
      chevron.simdEulerAngles.y = side * 0.54
    }
    buildArmor()
    if king {
      buildCharge()
    } else {
      // Each small patrol moves as one rigid unit. Batch its stationary pieces.
      let armor = body.flattenedClone()
      body.childNodes.forEach { $0.removeFromParentNode() }
      body.addChildNode(armor)
    }
    node.simdPosition = center.at(height)
  }

  @discardableResult
  private func plate(
    _ color: Int, _ p: SIMD3<Float>, _ size: SIMD3<Float>, bevel: CGFloat = 0.025,
    on parent: SCNNode? = nil
  )
    -> SCNNode
  {
    let box = SCNBox(
      width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: bevel
    )
    let n = (parent ?? body).part(box, color, p)
    n.geometry?.firstMaterial?.specular.contents = tint(0xbac5dc)
    n.geometry?.firstMaterial?.shininess = 0.72
    if color != 0xff733a && color != 0xff366a && color != 0x202039 {
      Bakery.metal(n, gold: color == 0xffb339 || color == 0xffcb47 || color == 0xf49526)
    }
    return n
  }

  private func buildArmor() {
    let steel = king ? 0x604484 : 0x536885
    let trim = king ? 0xffb339 : 0xadc5d9
    plate(steel, .init(0, 0.475, 0), .init(1.06, 0.68, 0.91), bevel: 0.092)
    plate(0x202039, .init(0, 0.495, 0.443), .init(0.91, 0.32, 0.074))
    plate(trim, .init(0, 0.74, 0), .init(1.095, 0.091, 0.953))
    plate(0x2a2c43, .init(0, 0.173, 0), .init(0.95, 0.122, 0.847))
    for sign: Float in [-1, 1] {
      let eye = plate(
        0xff733a, .init(sign * 0.199, 0.50, 0.489), .init(0.229, 0.08, 0.035), bevel: 0.009)
      eye.simdEulerAngles.z = sign * 0.34
      eye.geometry?.firstMaterial?.emission.contents = tint(0xe4470c)
      plate(0x303348, .init(sign * 0.321, 0.094, 0), .init(0.321, 0.173, 0.728))
      plate(trim, .init(sign * 0.521, 0.408, 0), .init(0.105, 0.38, 0.62))
      for j in -1...1 {
        let slot = plate(
          0x1b1e37, .init(sign * 0.579, 0.406 + Float(j) * 0.077, 0),
          .init(0.016, 0.029, 0.159), bevel: 0.006)
        slot.simdEulerAngles.x = 0.16
      }
      for z: Float in [-0.205, 0.205] {
        body.cylinder(
          0x445274, from: .init(sign * 0.57, 0.42, z), to: .init(sign * 0.60, 0.42, z),
          radius: 0.059
        )
      }
      // Recessed corner rivets, inset tread and the brushed rim of the visor.
      for y: Float in [0.26, 0.675] {
        body.cylinder(
          trim, from: .init(sign * 0.416, y, 0.445), to: .init(sign * 0.416, y, 0.469),
          radius: 0.033)
      }
      plate(0x121c37, .init(sign * 0.329, 0.095, 0.367), .init(0.235, 0.043, 0.012), bevel: 0.004)
      plate(trim, .init(sign * 0.205, 0.63, 0.49), .init(0.449, 0.034, 0.044), bevel: 0.009)
        .simdEulerAngles.z = sign * 0.18
      if king {
        let fist = SCNNode()
        body.addChildNode(fist)
        fists.append(fist)
        fist.simdPosition = .init(sign * 0.68, 0.355, 0)
        plate(0x372748, .zero, .init(0.329, 0.426, 0.64), bevel: 0.073, on: fist)
        plate(trim, .init(0, 0, 0.147), .init(0.359, 0.47, 0.12), bevel: 0.038, on: fist)
        for k in -1...1 {
          plate(steel, .init(Float(k) * 0.105, 0, 0.324), .init(0.098, 0.32, 0.087), on: fist)
        }
        fist.cylinder(
          0xffcf65, from: .init(sign * 0.15, 0, -0.09), to: .init(sign * 0.197, 0, -0.09),
          radius: 0.105)
        plate(0xf49526, .init(sign * 0.365, 0.902, 0), .init(0.091, 0.29, 0.68))
      }
    }
    if king {
      plate(0xe88531, .init(0, 0.828, 0), .init(0.78, 0.158, 0.687))
      for i in -1...1 {
        let x = Float(i) * 0.314
        let point = plate(0xffcb47, .init(x, 0.926, 0.361), .init(0.224, 0.224, 0.105))
        point.simdEulerAngles.z = .pi / 4
        let jewel = plate(0xff366a, .init(x, 0.92, 0.424), .init(0.098, 0.098, 0.032), bevel: 0.01)
        jewel.simdEulerAngles.z = .pi / 4
        plates.append(jewel)
      }
      warning.geometry = SCNTorus(ringRadius: 1.36, pipeRadius: 0.052)
      warning.geometry?.firstMaterial?.diffuse.contents = tint(0xff4829)
      warning.geometry?.firstMaterial?.emission.contents = tint(0xfb3318)
      warning.simdPosition.y = 0.062
      warning.isHidden = true
      node.addChildNode(warning)
    }
    for i in -1...1 {
      plate(trim, .init(Float(i) * 0.113, 0.255, 0.457), .init(0.055, 0.082, 0.031), bevel: 0.008)
    }
    lid.geometry?.firstMaterial?.emission.contents = tint(0x593500)
  }

  func patrol(_ time: Float) {
    guard !defeated else { return }
    let t = time * 0.95 + offset
    position = center + path * sin(t)
    node.simdPosition = position.at(base)
    body.simdEulerAngles.y = 0.45 * cos(t)
  }

  // The arrow stays on the ground when the king leans and moves his arms.
  private func buildCharge() {
    node.addChildNode(lane)
    pivot.addChildNode(streaks)
    func mark(_ parent: SCNNode, _ size: SIMD3<Float>, _ p: SIMD3<Float>, _ color: Int) -> SCNNode {
      let bar = parent.part(
        SCNBox(
          width: CGFloat(size.x), height: CGFloat(size.y),
          length: CGFloat(size.z), chamferRadius: 0.008), color, p)
      bar.geometry?.firstMaterial?.lightingModel = .constant
      bar.castsShadow = false
      return bar
    }
    for side: Float in [-1, 1] {
      _ = mark(lane, .init(0.068, 0.028, 1), .init(side * 0.69, 0.052, 0.5), 0xff563e)
      for i in 1...3 {
        let arrow = mark(
          lane, .init(0.49, 0.021, 0.045), .init(side * 0.206, 0.068, Float(i) * 0.236), 0xff5532)
        arrow.simdEulerAngles.y = side * 0.16
        _ = mark(
          streaks, .init(0.058, 0.048, 0.61 + Float(i) * 0.36),
          .init(side * (0.69 + Float(i) * 0.13), 0.09 + Float(i) * 0.09, -1.08),
          i == 2 ? 0xff8e45 : 0xffe889)
      }
    }
    lane.isHidden = true
    streaks.isHidden = true
  }

  private func pose(pitch: Float = 0, lift: Float = 0, arms: Float = 0, roll: Float = 0) {
    body.simdEulerAngles = .init(pitch, 0, roll)
    body.simdPosition.y = lift
    for (i, fist) in fists.enumerated() {
      let side: Float = i == 0 ? -1 : 1
      fist.simdPosition = .init(
        side * (0.68 + 0.09 * abs(arms)), 0.355 + 0.105 * abs(arms), 0.39 * arms)
      fist.simdEulerAngles.x = -0.19 * arms
    }
  }

  // Commit to a point past the rider when the warning starts. The part of the
  // summit in front of the mill is convex, so the whole charge stays on land.
  private func target(past player: GroundPoint) -> GroundPoint {
    let delta = player - position
    let axis = simd_length_squared(delta) > 0.0001 ? simd_normalize(delta) : GroundPoint(0, 1)
    var offset = player + axis * 1.45 - center
    offset.y = max(-2.9, offset.y)
    let goal = center + offset * min(1, 5.54 / max(0.001, simd_length(offset)))
    if simd_distance(goal, position) < 1.45 {
      return center + GroundPoint(position.x >= center.x ? -2.6 : 2.6, 1.05)
    }
    return goal
  }

  @discardableResult
  func confront(_ player: GroundPoint, dt: Float) -> Bool {
    guard !defeated else { return false }
    cooldown = max(0, cooldown - dt)
    timer -= dt
    switch motion {
    case .rest:
      let v = player - position
      let turn = atan2(v.x, v.y) - yaw
      yaw += atan2(sin(turn), cos(turn)) * min(1, dt * 7)
      pose(arms: 0.10 * sin(timer * 5))
      if timer <= 0 { signalRush(to: target(past: player), after: 0.62 + 0.1 * Float(health)) }
    case .signal:
      let t = min(1, 1 - timer / telegraphDuration)
      let dir = destination - origin
      let turn = atan2(dir.x, dir.y) - yaw
      yaw += atan2(sin(turn), cos(turn)) * min(1, dt * 20)
      warning.opacity = CGFloat(0.65 + 0.35 * cos(timer * 28))
      warning.simdScale = .init(repeating: 1.32 - 0.32 * t)
      lane.opacity = CGFloat(0.5 + 0.47 * t)
      pose(pitch: -0.17 * t, lift: 0.1 * t, arms: -t, roll: 0.045 * t * sin(timer * 61))
      if timer <= 0 {
        motion = .rush
        timer = rushDuration
        warning.isHidden = true
        lane.isHidden = true
        streaks.isHidden = false
        yaw = atan2(dir.x, dir.y)
        pivot.simdEulerAngles.y = yaw
        return !retreat
      }
    case .rush:
      let t = min(1, 1 - timer / rushDuration)
      let d = t * t * (3 - 2 * t)
      position = origin + (destination - origin) * d
      node.simdPosition = position.at(base)
      let lunge = sin(t * .pi)
      pose(pitch: 0.27 * lunge, lift: 0.16 * lunge, arms: min(1, t * 6), roll: 0.028 * sin(t * 21))
      streaks.opacity = CGFloat(lunge)
      if timer <= 0 {
        motion = .brake
        timer = 0.34
        streaks.isHidden = true
        lid.geometry?.firstMaterial?.emission.contents = tint(0x593500)
      }
    case .brake:
      let t = min(1, 1 - timer / 0.34)
      pose(pitch: -0.18 * sin(2 * .pi * t) * (1 - t), lift: 0.14 * sin(.pi * t), arms: 1 - t)
      if timer <= 0 { rest(1.04 + 0.23 * Float(health)) }
    }
    pivot.simdEulerAngles.y = yaw
    return false
  }

  private func signalRush(to target: GroundPoint, after delay: Float, dodge: Bool = false) {
    origin = position
    destination = target
    retreat = dodge
    let dir = target - origin
    let distance = simd_length(dir)
    rushDuration = dodge ? 0.44 : max(0.42, distance / (16.5 - Float(health)))
    telegraphDuration = delay
    timer = delay
    motion = .signal
    lane.simdScale.z = distance
    lane.simdEulerAngles.y = atan2(dir.x, dir.y)
    lane.isHidden = dodge
    warning.opacity = 1
    warning.isHidden = false
    lid.geometry?.firstMaterial?.emission.contents = tint(0xff361c)
  }

  private func rest(_ duration: Float) {
    timer = duration
    motion = .rest
    warning.isHidden = true
    lane.isHidden = true
    streaks.isHidden = true
    pose()
    if king { lid.geometry?.firstMaterial?.emission.contents = tint(0x593500) }
  }

  func strike(from player: GroundPoint) {
    guard !defeated && cooldown == 0 else { return }
    health -= 1
    rest(0.85)
    if king { plates[health].isHidden = true }
    if defeated {
      let spin = SCNAction.rotateBy(x: -1.25, y: 0.8, z: 0.42, duration: 0.32)
      let lift = SCNAction.moveBy(x: 0, y: 0.55, z: 0, duration: 0.32)
      node.runAction(.group([spin, lift, .fadeOut(duration: 0.34)]))
    } else {
      cooldown = 0.65
      // Get clear of the next automatic bounce, while letting a player
      // who follows the king in midair chain a second stomp.
      let dodge = GroundPoint(player.x >= center.x ? -2.95 : 2.95, health == 1 ? 1.67 : -0.42)
      signalRush(to: center + dodge, after: 0.32, dodge: true)
      body.runAction(
        .repeat(
          .sequence([.fadeOpacity(to: 0.39, duration: 0.085), .fadeIn(duration: 0.085)]), count: 3))
    }
  }

  func reset(remaining: Int) {
    node.removeAllActions()
    body.removeAllActions()
    yaw = 0
    pivot.simdEulerAngles = .zero
    rest(1.35)
    health = max(0, min(king ? 3 : 1, remaining))
    node.opacity = defeated ? 0 : 1
    body.opacity = 1
    node.simdEulerAngles = .zero
    cooldown = 0
    position = center
    node.simdPosition = center.at(base)
    for (i, gem) in plates.enumerated() { gem.isHidden = i >= health }
  }
}
