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
final class SweetFoe: IslandFoe {
  enum Kind { case mochi, konpeito, ghost }

  let node = SCNNode()
  let kind: Kind
  private let shadow = SCNNode()
  private let body, face: SCNNode
  private var spikes: SCNNode?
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
    let model: String
    switch kind {
    case .mochi: model = "Mochi"
    case .konpeito: model = "Konpeito"
    case .ghost: model = "Ghost"
    }
    body = ModelLibrary.load("Enemies/" + model)
    face = body.modelPart("Face")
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
    let disc = SCNCylinder(radius: 0.56, height: 0.01)
    disc.firstMaterial?.lightingModel = .constant
    disc.firstMaterial?.diffuse.contents = tint(0x483457)
    shadow.geometry = disc
    shadow.opacity = 0.21
    shadow.castsShadow = false
    // A ghost hovers beside its stepping stone, with nothing to shade.
    if kind != .ghost { node.addChildNode(shadow) }
    node.addChildNode(body)
    reset(remaining: .max)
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
      // The tips recede into the core around their common centre.
      spikes?.simdScale = .init(repeating: 0.6 + 0.4 * spike)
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
