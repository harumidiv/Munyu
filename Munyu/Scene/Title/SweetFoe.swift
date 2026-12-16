import SceneKit

// Everything that can hurt the rider or be stomped shares one contact rule.
protocol IslandFoe: AnyObject {
  var node: SCNNode { get }
  var position: GroundPoint { get }
  var base: Float { get }
  var top: Float { get }
  var reach: Float { get }
  var king: Bool { get }
  var health: Int { get }
  var cooldown: Float { get }
  /// Landing on it hurts, unless the rider is pressing down.
  var spiky: Bool { get }
  /// The ripple of a press on the same floor reaches it.
  var squishy: Bool { get }
  /// How far below the lid a falling rider still counts as being above it.
  var forgiveness: Float { get }
  var bounce: Float { get }
  var hint: String { get }
  func patrol(_ time: Float, player: SIMD3<Float>, dt: Float)
  func strike(from player: GroundPoint)
  func reset(remaining: Int)
}

extension IslandFoe {
  var defeated: Bool { health == 0 }
}

extension IronGuard: IslandFoe {
  var spiky: Bool { false }
  var squishy: Bool { false }
  var forgiveness: Float { 0.045 }
  var bounce: Float { king ? 10 : 10.8 }
  var hint: String { king ? "王冠を上から踏もう！" : "上から金の天板を狙おう！" }
  func patrol(_ time: Float, player: SIMD3<Float>, dt: Float) { patrol(time) }
}

struct FoeSpot {
  enum Kind: Equatable {
    case iron(GroundPoint)
    case sweet(SweetFoe.Kind, roam: Float)
  }
  let surface: Int
  let center: GroundPoint
  let kind: Kind

  func spawn(height: Float, phase: Float) -> IslandFoe {
    switch kind {
    case .iron(let path):
      return IronGuard(center: center, path: path, height: height, phase: phase)
    case .sweet(let kind, let roam):
      return SweetFoe(kind, home: center, roam: roam, height: height, phase: phase)
    }
  }
}

extension CandyIsland {
  // The order is the bit order of the saved progress. Only append to it.
  static let foes: [FoeSpot] = [
    .init(surface: 0, center: .init(0, 8.01), kind: .iron(.init(1.54, 0))),
    .init(surface: 1, center: .init(-9.9, 3.7), kind: .sweet(.mochi, roam: 1.1)),
    .init(surface: 2, center: .init(9.2, 7.6), kind: .sweet(.konpeito, roam: 0.5)),
    .init(surface: 4, center: .init(-7.56, -3.35), kind: .iron(.init(0.3, 1.28))),
    .init(surface: 5, center: .init(8.2, -3.6), kind: .sweet(.mochi, roam: 1.2)),
    .init(surface: 3, center: .init(0, 1.29), kind: .iron(.init(1.56, 0))),
    .init(surface: 16, center: .init(-20.3, 5.2), kind: .sweet(.konpeito, roam: 0.7)),
    .init(surface: 17, center: .init(20.14, 6.24), kind: .iron(.init(-0.28, 1.87))),
    .init(surface: 18, center: .init(-19.3, -7.4), kind: .sweet(.mochi, roam: 1.3)),
    .init(surface: 19, center: .init(19.2, -7.2), kind: .sweet(.konpeito, roam: 0.8)),
    .init(surface: 20, center: .init(0, -10.77), kind: .iron(.init(1.96, 0))),
    .init(surface: 0, center: .init(-4.9, 5.8), kind: .sweet(.mochi, roam: 1.2)),
    .init(surface: 0, center: .init(3.2, 9.6), kind: .sweet(.konpeito, roam: 0.6)),
    .init(surface: 17, center: .init(22.4, 7.4), kind: .sweet(.mochi, roam: 1)),
    // Candyfloss ghosts circle the stepping stones between the islands.
    .init(surface: 21, center: .init(-15.05, 5.92), kind: .sweet(.ghost, roam: 1.7)),
    .init(surface: 22, center: .init(15.57, 5.47), kind: .sweet(.ghost, roam: 1.7)),
    .init(surface: 15, center: .init(0, -5.41), kind: .sweet(.ghost, roam: 1.8)),
    .init(surface: 30, center: .init(0, -17.18), kind: .sweet(.ghost, roam: 1.8)),
  ]
}

// The soft residents. A mochi hops after the rider and shrinks when squashed,
// a konpeito draws its spikes in and out, and a ghost drifts over the gaps.
final class SweetFoe: IslandFoe {
  enum Kind { case mochi, konpeito, ghost }

  let node = SCNNode()
  let kind: Kind
  private let body = SCNNode(), shadow = SCNNode(), face = SCNNode()
  private var spikes = [SCNNode]()
  private let shell = SCNMaterial()
  private let home: GroundPoint
  private let roam: Float
  private let floor: Float
  private let phase: Float
  private(set) var position: GroundPoint
  private(set) var health: Int
  private(set) var cooldown: Float = 0
  private var clock: Float
  private var lift: Float = 0, squash: Float = 1
  private var origin: GroundPoint, target: GroundPoint
  private var airborne = false
  private var hops = 0
  private var spike: Float = 1

  let king = false
  var fullHealth: Int { kind == .mochi ? 2 : 1 }
  private var size: Float { kind == .mochi && health < 2 ? 0.7 : 1 }
  var base: Float { floor + lift }
  var top: Float {
    switch kind {
    case .mochi: return base + 0.86 * size * squash
    case .konpeito: return base + 0.98 + 0.2 * spike
    case .ghost: return base + 0.94
    }
  }
  var reach: Float { kind == .mochi ? 0.22 + 0.6 * size : 0.78 }
  var spiky: Bool { kind == .konpeito && spike > 0.35 }
  var squishy: Bool { kind != .ghost }
  var forgiveness: Float { 0.26 }
  var bounce: Float { kind == .konpeito ? 10.8 : 12.4 }
  var hint: String {
    switch kind {
    case .mochi: return "もちは上から2回、むにゅっと踏もう！"
    case .konpeito: return "トゲが引っ込んだら踏もう！ プレスでも割れるよ"
    case .ghost: return "わたあめおばけは上から踏むと大ジャンプ！"
    }
  }

  init(_ kind: Kind, home: GroundPoint, roam: Float, height: Float, phase: Float) {
    self.kind = kind
    self.home = home
    self.roam = roam
    self.phase = phase
    floor = height
    clock = phase
    position = home
    origin = home
    target = home
    health = kind == .mochi ? 2 : 1
    let disc = SCNCylinder(radius: 0.56, height: 0.01)
    disc.firstMaterial?.lightingModel = .constant
    disc.firstMaterial?.diffuse.contents = tint(0x483457)
    shadow.geometry = disc
    shadow.opacity = 0.21
    shadow.castsShadow = false
    // A ghost hovers beside its stepping stone, with nothing to shade.
    if kind != .ghost { node.addChildNode(shadow) }
    node.addChildNode(body)
    switch kind {
    case .mochi: buildMochi()
    case .konpeito: buildKonpeito()
    case .ghost: buildGhost()
    }
    reset(remaining: .max)
  }

  // MARK: Looks

  @discardableResult
  private func oval(_ parent: SCNNode, _ color: Int, _ p: SIMD3<Float>, _ s: SIMD3<Float>)
    -> SCNNode
  {
    let shape = SCNSphere(radius: 1)
    shape.segmentCount = 16
    shape.firstMaterial?.diffuse.contents = tint(color)
    shape.firstMaterial?.specular.contents = tint(0x414047)
    let n = SCNNode(geometry: shape)
    n.simdPosition = p
    n.simdScale = s
    parent.addChildNode(n)
    return n
  }

  private func buildFace(y: Float, z: Float, cheeks: Int, angry: Bool = false) {
    body.addChildNode(face)
    face.simdPosition = .init(0, y, z)
    for side: Float in [-1, 1] {
      oval(face, 0x482539, .init(side * 0.17, 0.04, 0), .init(0.055, 0.08, 0.035))
      oval(face, 0xffffff, .init(side * 0.17 - 0.013, 0.07, 0.03), .init(repeating: 0.018))
      oval(face, cheeks, .init(side * 0.3, -0.06, -0.035), .init(0.075, 0.045, 0.03))
      if angry {
        oval(face, 0x482539, .init(side * 0.17, 0.155, 0), .init(0.09, 0.018, 0.03))
          .simdEulerAngles.z = side * 0.42
      }
    }
    oval(face, 0x482539, .init(0, -0.055, 0.01), .init(0.045, 0.028, 0.02))
  }

  private func buildMochi() {
    var dough = Skin(.cream)
    dough.rings(40, rows: 19) { i, a in
      // A slumped dome with a wide, rounded foot.
      let v = (Float(i) / 18 - 0.5) * 3.13
      let h = 0.43 + 0.43 * sin(v)
      let r = 0.62 * pow(max(0.0001, cos(v)), 0.74) * (1.07 - 0.2 * h)
      let color = blend(rgb(0xffa9c4), rgb(0xfff0f2), h * 1.35)
      return (ring(r, h, a), color)
    }
    dough.mount(on: body)
    // A leaf wrapped over the crown, like a sakura mochi.
    for side: Float in [-1, 1] {
      oval(body, 0x74b85f, .init(side * 0.14, 0.84, -0.04), .init(0.2, 0.035, 0.11))
        .simdEulerAngles.z = side * -0.3
    }
    buildFace(y: 0.45, z: 0.565, cheeks: 0xff7d9c)
  }

  private func buildKonpeito() {
    let core = SCNSphere(radius: 0.48)
    core.segmentCount = 28
    shell.specular.contents = UIColor.white
    shell.shininess = 0.6
    core.materials = [shell]
    let ball = SCNNode(geometry: core)
    ball.simdPosition.y = 0.5
    body.addChildNode(ball)
    let cone = SCNCone(topRadius: 0.012, bottomRadius: 0.15, height: 0.36)
    cone.radialSegmentCount = 12
    cone.materials = [shell]
    for i in 0..<26 {
      let h = 1 - 2 * (Float(i) + 0.5) / 26
      let a = Float(i) * 2.39996
      let dir = SIMD3<Float>(sin(a) * sqrt(1 - h * h), h, cos(a) * sqrt(1 - h * h))
      // Keep the face and the floor clear.
      if dir.z > 0.72 || dir.y < -0.72 { continue }
      let thorn = SCNNode(geometry: cone)
      thorn.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: dir)
      ball.addChildNode(thorn)
      spikes.append(thorn)
    }
    buildFace(y: 0.52, z: 0.46, cheeks: 0xff8fae, angry: true)
  }

  private func buildGhost() {
    var fluff = Skin(.cream)
    fluff.bead(.init(0, 0.5, 0), .init(0.47, 0.44, 0.44), rgb(0xffdff0), sides: 24)
    for i in 0..<20 {
      let h = 0.9 - 1.5 * Float(i) / 20
      let a = Float(i) * 2.39996
      let r = sqrt(max(0, 1 - h * h))
      // Leave a hollow in the floss for the face.
      if cos(a) * r > 0.55 && abs(h) < 0.6 { continue }
      let p = Point(sin(a) * r * 0.4, 0.52 + h * 0.36, cos(a) * r * 0.34)
      let color = i % 3 == 0 ? rgb(0xbfe6ff) : i % 3 == 1 ? rgb(0xffc5e2) : rgb(0xfff4fb)
      fluff.bead(p, Point(repeating: 0.18 + 0.03 * cos(a * 5)), color, sides: 20)
    }
    // A curl of sugar trails off behind.
    for i in 0..<5 {
      let t = Float(i) / 4
      fluff.bead(
        .init(0.08 * sin(t * 5), 0.2 - 0.16 * t, -0.2 - 0.32 * t),
        Point(repeating: 0.2 - 0.14 * t), rgb(0xffd3ea), sides: 18)
    }
    fluff.mount(on: body)
    buildFace(y: 0.5, z: 0.45, cheeks: 0xff8fc0)
  }

  // MARK: Motion

  func patrol(_ time: Float, player: SIMD3<Float>, dt: Float) {
    guard !defeated else { return }
    cooldown = max(0, cooldown - dt)
    clock += dt
    switch kind {
    case .mochi: hop(after: player, dt)
    case .konpeito: prickle()
    case .ghost: drift()
    }
    place()
  }

  private func hop(after player: SIMD3<Float>, _ dt: Float) {
    if health < 2 { clock += dt * 0.35 }
    let period: Float = 1.2
    let t = clock.truncatingRemainder(dividingBy: period) / period
    let ground: Float = 0.5
    if t < ground {
      if airborne {
        airborne = false
        position = target
      }
      lift = 0
      // Wobble on landing, then gather for the next hop.
      let wobble = 0.3 * exp(-t * 11) * cos(t * 42)
      let gather = max(0, t / ground - 0.6) / 0.4
      squash = 1 - wobble - 0.26 * gather
    } else {
      if !airborne {
        airborne = true
        chooseHop(player)
      }
      let u = (t - ground) / (1 - ground)
      position = origin + (target - origin) * u
      lift = 0.72 * 4 * u * (1 - u)
      squash = 1 + 0.2 * abs(1 - 2 * u)
    }
  }

  private func chooseHop(_ player: SIMD3<Float>) {
    origin = position
    let p = GroundPoint(player.x, player.z)
    let delta = p - position
    let awake = simd_distance(p, home) < roam + 2.8 && abs(player.y - floor) < 2.2
    hops += 1
    let a = Float(hops) * 2.39996 + phase
    let step =
      awake && simd_length(delta) > 0.01
      ? simd_normalize(delta) * min(1.15, simd_length(delta))
      : home + GroundPoint(sin(a), cos(a)) * roam * 0.7 - position
    target = position + step
    // Never leave its own patch of icing.
    let out = target - home
    if simd_length(out) > roam { target = home + simd_normalize(out) * roam }
    if awake { turn(towards: delta) } else { turn(towards: step) }
  }

  private func turn(towards v: GroundPoint) {
    guard simd_length_squared(v) > 0.0001 else { return }
    body.simdEulerAngles.y = atan2(v.x, v.y)
  }

  private func prickle() {
    let a = clock * 0.55
    position = home + GroundPoint(sin(a), cos(a)) * roam
    let t = clock.truncatingRemainder(dividingBy: 4.4)
    // Spikes out, draw in, a window to stomp, then a shiver before they return.
    switch t {
    case ..<2: spike = 1
    case ..<2.3: spike = 1 - (t - 2) / 0.3
    case ..<4.2: spike = 0
    default: spike = (t - 4.2) / 0.2
    }
    let shiver: Float = t > 3.6 && t < 4.2 ? 0.07 * sin(t * 70) : 0
    body.simdEulerAngles = .init(0, 0.5 * sin(a * 1.7), shiver)
  }

  private func drift() {
    let a = clock * 0.9
    position = home + GroundPoint(sin(a), cos(a)) * roam
    lift = 1.5 + 0.35 * sin(clock * 1.9)
    squash = 1 + 0.05 * sin(clock * 3.8)
    turn(towards: GroundPoint(cos(a), -sin(a)))
  }

  private func place() {
    node.simdPosition = position.at(floor)
    let wide = size / sqrt(max(0.2, squash))
    body.simdPosition.y = lift
    body.simdScale = .init(wide, size * squash, wide)
    shadow.simdScale = .init(size, 1, size) / (1 + lift * 0.4)
    shadow.simdPosition.y = 0.016
    if kind == .konpeito {
      for thorn in spikes {
        // Slide each cone along its own axis until only a sugary bump is left.
        thorn.simdPosition = thorn.simdOrientation.act(SIMD3(0, 0.37 + 0.19 * spike, 0))
      }
      // Gold always means it is safe to stomp, as on the iron guards.
      shell.diffuse.contents = spiky ? Self.danger : Self.safe
      face.simdScale.y = spiky ? 1 : 0.45
    }
  }
  private static let danger = tint(0x9a7bf0), safe = tint(0xffd24f)

  // MARK: Being squashed

  func strike(from player: GroundPoint) {
    guard !defeated && cooldown == 0 else { return }
    health -= 1
    if defeated {
      let flat = SCNAction.customAction(duration: 0.3) { [kind] n, elapsed in
        let t = min(1, Float(elapsed) / 0.3)
        n.simdScale =
          kind == .ghost
          ? .init(repeating: 1 + 0.6 * t) : .init(1 + 0.7 * t, 1 - 0.9 * t, 1 + 0.7 * t)
      }
      node.runAction(.sequence([flat, .fadeOut(duration: 0.16)]))
    } else {
      // The smaller mochi hops away from the stomp before it gives chase.
      cooldown = 0.55
      airborne = false
      clock = 0
      lift = 0
      let away = position - player
      let dir =
        simd_length_squared(away) > 0.0001 ? simd_normalize(away) : GroundPoint(1, 0)
      position += dir * 0.3
      let out = position - home
      if simd_length(out) > roam { position = home + simd_normalize(out) * roam }
      target = position
      place()
    }
  }

  func reset(remaining: Int) {
    node.removeAllActions()
    health = max(0, min(fullHealth, remaining))
    node.opacity = defeated ? 0 : 1
    node.simdScale = .one
    body.simdEulerAngles = .zero
    cooldown = 0
    clock = phase
    hops = 0
    airborne = false
    lift = kind == .ghost ? 1.5 : 0
    squash = 1
    spike = 1
    position = home
    origin = home
    target = home
    place()
  }
}
