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

// The soft residents. A mochi hops after the rider and shrinks when squashed,
// a konpeito draws its spikes in and out, and a ghost drifts over the gaps.
// Two shapes only appear as chiefs: a jelly that lands with a shock wave, and
// a snowman that slides at the rider and spins dizzy afterwards.
final class SweetFoe: IslandFoe {
  enum Kind { case mochi, konpeito, ghost, jelly, snowman }

  let node = SCNNode()
  let kind: Kind
  private let shadow = SCNNode()
  private let body, face: SCNNode
  private var spikes: SCNNode?
  private let shell = SCNMaterial()
  private let home: GroundPoint
  private let roam: Float
  /// The height of the cake it lives on.
  let floor: Float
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
  private enum Dash { case aim, rush, dizzy }
  private var dash = Dash.aim, dashTime: Float = 0
  private var aim = GroundPoint(0, 1)
  /// Set when a jelly lands, until the course asks for it.
  private var impact = false
  /// A chief is bigger, takes more stomps, and moves more boldly.
  let chief: Bool
  private let scale: Float

  let king = false
  var fullHealth: Int {
    switch (kind, chief) {
    case (.mochi, true): return 4
    case (_, true): return 3
    case (.mochi, false): return 2
    default: return 1
    }
  }
  private var size: Float {
    if chief { return scale * (1 - 0.1 * Float(fullHealth - health)) }
    return kind == .mochi && health < 2 ? 0.7 : 1
  }
  var base: Float { floor + lift }
  var top: Float {
    switch kind {
    case .mochi: return base + 0.86 * size * squash
    case .konpeito: return base + (0.98 + 0.2 * spike) * size
    case .ghost: return base + 0.94 * size
    case .jelly: return base + 0.8 * size * squash
    case .snowman: return base + 1.5 * size * squash
    }
  }
  var reach: Float {
    switch kind {
    case .mochi: return 0.22 + 0.6 * size
    case .jelly: return 0.2 + 0.5 * size
    case .snowman: return 0.1 + 0.55 * size
    default: return 0.78 * size
    }
  }
  var spiky: Bool { kind == .konpeito && spike > 0.35 }
  var squishy: Bool { kind != .ghost }
  /// The rider's shock-wave radius when a jelly chief lands, or nil.
  func takeImpact() -> Float? {
    guard impact else { return nil }
    impact = false
    return 1.6 + 1.4 * size
  }
  var forgiveness: Float { 0.26 }
  var bounce: Float { kind == .konpeito ? 10.8 : 12.4 }
  var hint: String {
    if chief {
      switch kind {
      case .konpeito: return "親分はトゲが引っ込んだすきに3回踏もう！"
      case .jelly: return "着地の波はジャンプでかわして、上から3回踏もう！"
      case .snowman: return "体当たりをよけて、目を回したすきに踏もう！"
      case .ghost: return "おばけが降りてきたら、上から3回踏もう！"
      case .mochi: return "親分は大きなもち！ 着地のすきに4回踏もう"
      }
    }
    switch kind {
    case .mochi: return "もちは上から2回、むにゅっと踏もう！"
    case .konpeito: return "トゲが引っ込んだら踏もう！ プレスでも割れるよ"
    case .ghost: return "わたあめおばけは上から踏むと大ジャンプ！"
    case .jelly, .snowman: return "上から踏もう！"
    }
  }

  init(
    _ kind: Kind, home: GroundPoint, roam: Float, height: Float, phase: Float,
    chief: Bool = false, colour: Int? = nil
  ) {
    self.kind = kind
    self.chief = chief
    switch (kind, chief) {
    case (_, false): scale = 1
    case (.mochi, true): scale = 2.1
    case (.snowman, true): scale = 1.2
    case (.ghost, true): scale = 1.8
    default: scale = 1.9
    }
    self.home = home
    self.roam = roam
    self.phase = phase
    floor = height
    clock = phase
    position = home
    origin = home
    target = home
    health = 1
    switch kind {
    case .mochi: body = ModelLibrary.load("Enemies/Mochi")
    case .konpeito: body = ModelLibrary.load("Enemies/Konpeito")
    case .ghost: body = ModelLibrary.load("Enemies/Ghost")
    case .jelly: body = Self.jellyModel()
    case .snowman: body = Self.snowmanModel()
    }
    face = body.childNode(withName: "Face", recursively: true) ?? body
    if let colour, kind != .jelly && kind != .snowman {
      // Give the chief its own copy of every material before colouring it.
      body.enumerateHierarchy { node, _ in
        guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
        geometry.materials = geometry.materials.map { material in
          let copy = material.copy() as? SCNMaterial ?? material
          copy.multiply.contents = tint(colour)
          return copy
        }
        node.geometry = geometry
      }
    }
    if kind == .konpeito {
      spikes = body.modelPart("Spikes")
      shell.specular.contents = UIColor.white
      shell.shininess = 0.6
      for name in ["P_Core_Candy", "P_Spikes_Candy"] {
        let node = body.modelPart(name)
        node.geometry = node.geometry?.copy() as? SCNGeometry
        node.geometry?.materials = [shell]
      }
    }
    if chief {
      let crownHeight: Float
      switch kind {
      case .mochi: crownHeight = 0.84
      case .konpeito: crownHeight = 1.16
      case .ghost: crownHeight = 0.92
      case .jelly: crownHeight = 0.8
      case .snowman: crownHeight = 1.42
      }
      body.addChildNode(Self.crown(on: crownHeight))
    }
    let disc = SCNCylinder(radius: 0.56, height: 0.01)
    disc.firstMaterial?.lightingModel = .constant
    disc.firstMaterial?.diffuse.contents = tint(0x483457)
    shadow.geometry = disc
    shadow.opacity = 0.21
    shadow.castsShadow = false
    // A ghost hovers beside its stepping stone, with nothing to shade.
    if kind != .ghost || chief { node.addChildNode(shadow) }
    node.addChildNode(body)
    reset(remaining: .max)
  }

  // MARK: Motion

  func patrol(_ time: Float, player: SIMD3<Float>, dt: Float) {
    guard !defeated else { return }
    cooldown = max(0, cooldown - dt)
    clock += dt
    switch kind {
    case .mochi, .jelly: hop(after: player, dt)
    case .konpeito: prickle()
    case .ghost: drift()
    case .snowman: slide(after: player, dt)
    }
    place()
  }

  private func hop(after player: SIMD3<Float>, _ dt: Float) {
    if !chief && health < 2 { clock += dt * 0.35 }
    // A wounded chief grows restless and hops more often.
    let jelly = kind == .jelly
    let period: Float =
      jelly ? 2 - 0.15 * Float(fullHealth - health)
      : chief ? 1.25 - 0.1 * Float(fullHealth - health) : 1.2
    let t = clock.truncatingRemainder(dividingBy: period) / period
    let ground: Float = jelly ? 0.55 : 0.5
    if t < ground {
      if airborne {
        airborne = false
        position = target
        // The whole ledge quivers when the big jelly comes down.
        if jelly { impact = true }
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
      lift = (jelly ? 2.1 : chief ? 1.25 : 0.72) * 4 * u * (1 - u)
      squash = 1 + 0.2 * abs(1 - 2 * u)
    }
  }

  private func chooseHop(_ player: SIMD3<Float>) {
    origin = position
    let p = GroundPoint(player.x, player.z)
    let delta = p - position
    let awake = simd_distance(p, home) < roam + (chief ? 5 : 2.8) && abs(player.y - floor) < 2.2
    hops += 1
    let a = Float(hops) * 2.39996 + phase
    let step =
      awake && simd_length(delta) > 0.01
      ? simd_normalize(delta) * min(kind == .jelly ? 2.6 : chief ? 1.9 : 1.15, simd_length(delta))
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

  /// Shivers while it takes aim, slides straight at the rider, then spins dizzy.
  private func slide(after player: SIMD3<Float>, _ dt: Float) {
    dashTime += dt
    let p = GroundPoint(player.x, player.z)
    let awake = simd_distance(p, home) < roam + 5 && abs(player.y - floor) < 2.2
    switch dash {
    case .aim:
      let delta = awake ? p - position : home - position
      if simd_length(delta) > 0.01 {
        aim = simd_normalize(delta)
        turn(towards: delta)
      }
      squash = 1 - 0.06 * sin(dashTime * 24) * min(1, dashTime)
      let wound = 0.15 * Float(fullHealth - health)
      if dashTime > 1.1 - wound && (awake || simd_distance(position, home) > 0.3) {
        dash = .rush
        dashTime = 0
      }
    case .rush:
      squash = 1.04
      position += aim * 7 * dt
      let out = position - home
      if simd_length(out) > roam || dashTime > 1 {
        if simd_length(out) > roam { position = home + simd_normalize(out) * roam }
        dash = .dizzy
        dashTime = 0
      }
    case .dizzy:
      squash = 1
      body.simdEulerAngles.y += dt * 11 * max(0, 1 - dashTime / 1.9)
      body.simdEulerAngles.z = 0.12 * sin(dashTime * 9)
      if dashTime > 1.9 {
        body.simdEulerAngles.z = 0
        dash = .aim
        dashTime = 0
      }
    }
  }

  private func drift() {
    let a = clock * (chief ? 0.5 : 0.9)
    position = home + GroundPoint(sin(a), cos(a)) * roam
    lift = chief ? swoop() : 1.5 + 0.35 * sin(clock * 1.9)
    squash = 1 + 0.05 * sin(clock * 3.8)
    turn(towards: GroundPoint(cos(a), -sin(a)))
  }

  /// A chief ghost floats out of reach, then sinks low for a while to be stomped.
  private func swoop() -> Float {
    let t = clock.truncatingRemainder(dividingBy: 5.6)
    let high = 2.7 + 0.3 * sin(clock * 1.9), low = 0.3 + 0.08 * sin(clock * 3)
    let ease = { (u: Float) in u * u * (3 - 2 * u) }
    switch t {
    case ..<2.8: return high
    case ..<3.4: return high + (low - high) * ease((t - 2.8) / 0.6)
    case ..<5: return low
    default: return low + (high - low) * ease((t - 5) / 0.6)
    }
  }

  private func place() {
    node.simdPosition = position.at(floor)
    let wide = size / sqrt(max(0.2, squash))
    body.simdPosition.y = lift
    body.simdScale = .init(wide, size * squash, wide)
    shadow.simdScale = .init(size, 1, size) / (1 + lift * 0.4)
    shadow.simdPosition.y = 0.016
    if kind == .konpeito {
      // The tips recede into the core around their common centre.
      spikes?.simdScale = .init(repeating: 0.6 + 0.4 * spike)
      // Gold always means it is safe to stomp, as on the iron guards.
      shell.diffuse.contents = spiky ? Self.danger : Self.safe
      face.simdScale.y = spiky ? 1 : 0.45
    }
  }
  private static let danger = tint(0x9a7bf0), safe = tint(0xffd24f)

  private static func eyes(at height: Float, apart: Float, forward: Float) -> SCNNode {
    let eyes = SCNNode()
    eyes.name = "Face"
    let ink = SCNMaterial()
    ink.diffuse.contents = tint(0x2b2140)
    ink.specular.contents = UIColor.white
    for side: Float in [-1, 1] {
      let eye = SCNNode(geometry: SCNSphere(radius: 0.075))
      eye.geometry?.materials = [ink]
      eye.simdPosition = .init(side * apart, height, forward)
      eye.simdScale = .init(1, 1.35, 0.6)
      eyes.addChildNode(eye)
    }
    return eyes
  }

  /// A see-through cube of blue jelly with a darker heart.
  private static func jellyModel() -> SCNNode {
    let root = SCNNode()
    let skin = SCNMaterial()
    skin.diffuse.contents = tint(0x30dbfa).withAlphaComponent(0.72)
    skin.specular.contents = UIColor.white
    skin.shininess = 0.9
    skin.transparencyMode = .dualLayer
    skin.blendMode = .alpha
    let cube = SCNBox(width: 1, height: 0.8, length: 1, chamferRadius: 0.24)
    cube.materials = [skin]
    let shell = SCNNode(geometry: cube)
    shell.simdPosition.y = 0.4
    root.addChildNode(shell)
    let core = SCNNode(geometry: SCNSphere(radius: 0.2))
    core.geometry?.firstMaterial?.diffuse.contents = tint(0xff79bc)
    core.geometry?.firstMaterial?.emission.contents = tint(0x6a1040)
    core.simdPosition.y = 0.36
    root.addChildNode(core)
    root.addChildNode(eyes(at: 0.5, apart: 0.19, forward: 0.49))
    return root
  }

  /// Two snowballs, a carrot nose and coal buttons.
  private static func snowmanModel() -> SCNNode {
    let root = SCNNode()
    let snow = SCNMaterial()
    snow.diffuse.contents = tint(0xf6fbff)
    snow.specular.contents = tint(0xcfe6ff)
    let belly = SCNNode(geometry: SCNSphere(radius: 0.5))
    belly.geometry?.materials = [snow]
    belly.simdPosition.y = 0.48
    root.addChildNode(belly)
    let head = SCNNode(geometry: SCNSphere(radius: 0.34))
    head.geometry?.materials = [snow]
    head.simdPosition.y = 1.08
    root.addChildNode(head)
    let nose = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.06, height: 0.3))
    nose.geometry?.firstMaterial?.diffuse.contents = tint(0xff8a3d)
    nose.simdEulerAngles.x = .pi / 2
    nose.simdPosition = .init(0, 1.06, 0.46)
    root.addChildNode(nose)
    let coal = SCNMaterial()
    coal.diffuse.contents = tint(0x2b2140)
    for (i, y) in [Float(0.62), 0.42].enumerated() {
      let button = SCNNode(geometry: SCNSphere(radius: 0.05))
      button.geometry?.materials = [coal]
      button.simdPosition = .init(0, y, 0.47 - Float(i) * 0.01)
      root.addChildNode(button)
    }
    let scarf = SCNNode(geometry: SCNTorus(ringRadius: 0.3, pipeRadius: 0.07))
    scarf.geometry?.firstMaterial?.diffuse.contents = tint(0xe8476a)
    scarf.simdPosition.y = 0.82
    root.addChildNode(scarf)
    root.addChildNode(eyes(at: 1.17, apart: 0.12, forward: 0.3))
    return root
  }

  /// A small gold crown marks the chief from across the course.
  private static func crown(on top: Float) -> SCNNode {
    let crown = SCNNode()
    let gold = SCNMaterial()
    gold.diffuse.contents = tint(0xffd24f)
    gold.emission.contents = tint(0x6a4300)
    gold.specular.contents = UIColor.white
    let band = SCNCylinder(radius: 0.26, height: 0.1)
    band.materials = [gold]
    crown.addChildNode(SCNNode(geometry: band))
    for i in 0..<5 {
      let a = Float(i) * 2 * .pi / 5
      let point = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.16))
      point.geometry?.materials = [gold]
      point.simdPosition = .init(0.22 * sin(a), 0.12, 0.22 * cos(a))
      crown.addChildNode(point)
    }
    crown.simdPosition.y = top
    crown.castsShadow = false
    return crown
  }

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
    } else if kind != .mochi {
      // A chief shudders and gathers itself again.
      cooldown = 0.7
      if kind == .snowman {
        dash = .aim
        dashTime = 0
      }
      node.runAction(
        .repeat(.sequence([.fadeOpacity(to: 0.4, duration: 0.08), .fadeIn(duration: 0.08)]), count: 3))
    } else {
      // The smaller mochi hops away from the stomp before it gives chase.
      cooldown = chief ? 0.8 : 0.55
      airborne = false
      clock = 0
      lift = 0
      let away = position - player
      let dir =
        simd_length_squared(away) > 0.0001 ? simd_normalize(away) : GroundPoint(1, 0)
      position += dir * (chief ? 1.2 : 0.3)
      if chief {
        node.runAction(
          .repeat(.sequence([.fadeOpacity(to: 0.4, duration: 0.08), .fadeIn(duration: 0.08)]), count: 3))
      }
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
    lift = kind == .ghost ? (chief ? 2.7 : 1.5) : 0
    squash = 1
    spike = 1
    dash = .aim
    dashTime = 0
    impact = false
    position = home
    origin = home
    target = home
    place()
  }
}
