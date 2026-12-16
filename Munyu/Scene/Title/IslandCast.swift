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
}

final class PogoRider {
  let node: SCNNode
  private let rider, head, coil: SCNNode
  private let ears, eyes: [SCNNode]

  init() {
    let model = ModelLibrary.load("Characters/Munyu")
    node = model
    rider = model.modelPart("Rider")
    head = model.modelPart("Head")
    coil = model.modelPart("Coil")
    ears = [model.modelPart("EarL"), model.modelPart("EarR")]
    eyes = [model.modelPart("EyeL"), model.modelPart("EyeR")]
    pose(compression: 0, speed: 0, time: 0)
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
    coil.simdScale.y = length / 0.36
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
    let armor = ModelLibrary.load(king ? "Enemies/King" : "Enemies/Guard")
    lid = armor.modelPart("P_Lid_Brass")
    lid.localPaint()?.emission.contents = tint(0x593500)
    if king {
      body.addChildNode(armor)
      fists = [armor.modelPart("FistL"), armor.modelPart("FistR")]
      plates = (0..<3).map { armor.modelPart("Jewel" + String($0)) }
      warning.geometry = SCNTorus(ringRadius: 1.36, pipeRadius: 0.052)
      warning.geometry?.firstMaterial?.diffuse.contents = tint(0xff4829)
      warning.geometry?.firstMaterial?.emission.contents = tint(0xfb3318)
      warning.simdPosition.y = 0.062
      warning.isHidden = true
      node.addChildNode(warning)
      buildCharge()
    } else {
      body.addChildNode(armor.flattenedClone())
    }
    node.simdPosition = center.at(height)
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

  /// Breaks off a charge and waits where it stands.
  func calm() {
    guard !defeated else { return }
    rest(1.35)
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
