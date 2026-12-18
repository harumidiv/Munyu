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

// The model name is also the filename under Models/Enemies.
final class SweetFoe: IslandFoe {
  enum Kind: String {
    case mochi = "Mochi", konpeito = "Konpeito", ghost = "Ghost"
    case sprout = "Sprout", sodaFish = "SodaFish", penguin = "Penguin"
    case emberPudding = "EmberPudding", comet = "Comet"
    case honeyBee = "HoneyBee", sodaCrab = "SodaCrab", walrus = "Walrus"
    case lavaDrake = "LavaDrake", moonOwl = "MoonOwl"

    var chief: Bool {
      switch self {
      case .honeyBee, .sodaCrab, .walrus, .lavaDrake, .moonOwl: return true
      default: return false
      }
    }

    var hint: String {
      switch self {
      case .honeyBee: return "急降下をかわして、花の上で休む間に踏もう！"
      case .sodaCrab: return "着地の波はジャンプでかわして、ハサミの間を踏もう！"
      case .walrus: return "突進をよけて、目を回したすきに踏もう！"
      case .lavaDrake: return "頭の炎が消えたら踏もう！ 炎が出ている間はプレス！"
      case .moonOwl: return "翼を広げて舞い降りたとき、王冠を踏もう！"
      case .sprout: return "ふたば豆は小さく跳ねたあとに踏もう！"
      case .sodaFish: return "ソーダうおは跳ねて下りてきたところを踏もう！"
      case .penguin: return "すべりペンギンが折り返すところを狙おう！"
      case .emberPudding: return "火のこプリンの炎が消えたら踏もう！ プレスも効くよ"
      case .comet: return "流れ星の子が低く飛ぶときに踏もう！"
      case .mochi: return "もちは上から2回、むにゅっと踏もう！"
      case .konpeito: return "トゲが引っ込んだら踏もう！ プレスでも割れるよ"
      case .ghost: return "わたあめおばけは上から踏むと大ジャンプ！"
      }
    }
  }

  let node = SCNNode()
  let kind: Kind
  private let shadow = SCNNode()
  private let body: SCNNode
  private var face, spikes, flame: SCNNode?
  private var left, right: SCNNode?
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
  /// Set when the crab lands, until the course asks for it.
  private var impact = false
  var chief: Bool { kind.chief }
  private var scale: Float {
    switch kind {
    case .honeyBee: return 1.56
    case .sodaCrab: return 1.7
    case .walrus: return 1.32
    case .lavaDrake: return 1.35
    case .moonOwl: return 1.48
    default: return 1
    }
  }

  let king = false
  var fullHealth: Int {
    if kind == .honeyBee { return 4 }
    if chief { return 3 }
    return kind == .mochi ? 2 : 1
  }
  private var size: Float {
    if chief { return scale * (1 - 0.1 * Float(fullHealth - health)) }
    return kind == .mochi && health < 2 ? 0.7 : 1
  }
  var base: Float { floor + lift }
  /// Heights are measured to the stomp surface, excluding the crown tips.
  var top: Float {
    let height: Float
    switch kind {
    case .mochi: height = 0.86
    case .konpeito: height = 0.98 + 0.2 * spike
    case .ghost: height = 0.94
    case .sprout: height = 0.85
    case .sodaFish: height = 0.83
    case .penguin: height = 1
    case .emberPudding: height = 0.77 + 0.45 * spike
    case .comet: height = 0.97
    case .honeyBee: height = 1.14
    case .sodaCrab: height = 0.98
    case .walrus: height = 1.46
    case .lavaDrake: height = 1.29 + 0.52 * spike
    case .moonOwl: height = 1.35
    }
    return base + height * size * squash
  }
  var reach: Float {
    switch kind {
    case .mochi: return 0.22 + 0.6 * size
    case .sprout, .sodaFish, .penguin, .comet: return 0.66
    case .emberPudding: return 0.7
    case .sodaCrab: return 0.92 * size
    case .walrus: return 0.86 * size
    default: return 0.78 * size
    }
  }
  var spiky: Bool {
    (kind == .konpeito || kind == .emberPudding || kind == .lavaDrake) && spike > 0.35
  }
  var squishy: Bool { kind != .ghost && kind != .moonOwl && kind != .comet && kind != .honeyBee }
  /// The radius of the shock wave when a crab lands, or nil.
  func takeImpact() -> Float? {
    guard impact else { return nil }
    impact = false
    return 1.6 + 1.4 * size
  }
  var forgiveness: Float { 0.26 }
  var bounce: Float { kind == .konpeito ? 10.8 : 12.4 }
  var hint: String { kind.hint }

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
    health = 1
    body = ModelLibrary.load("Enemies/" + kind.rawValue)
    switch kind {
    case .honeyBee, .sodaCrab, .walrus, .moonOwl:
      left = body.modelPart("ArmL")
      right = body.modelPart("ArmR")
    case .lavaDrake, .emberPudding:
      flame = body.modelPart("Flame")
    default: break
    }
    if kind == .konpeito {
      face = body.modelPart("Face")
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
    clock += kind == .mochi && health < 2 ? 1.35 * dt : dt
    switch kind {
    case .mochi, .sprout, .sodaCrab: hop(after: player)
    case .konpeito, .lavaDrake, .emberPudding: prickle()
    case .ghost: drift()
    case .moonOwl: swoop()
    case .walrus: slide(after: player, dt)
    case .honeyBee: dive(after: player, dt)
    case .penguin, .sodaFish, .comet: weave()
    }
    place()
  }

  /// Figure eights keep the small residents inside their patch even on a narrow slope.
  private func weave() {
    let speed: Float = kind == .penguin ? 1.85 : kind == .sodaFish ? 1.25 : 1.55
    let a = clock * speed
    let side = sin(a)
    position = home + GroundPoint(side, 0.38 * sin(2 * a)) * roam
    turn(towards: GroundPoint(cos(a), 0.76 * cos(2 * a)))
    switch kind {
    case .penguin:
      body.simdEulerAngles.z = 0.27 * side
      squash = 1 - 0.15 * abs(cos(a))
    case .sodaFish:
      // A brief pause on the ground between breaches.
      let t = clock.truncatingRemainder(dividingBy: 2) / 1.35
      lift = max(0, 1.5 * 4 * t * (1 - t))
      body.simdEulerAngles.x = t < 1 ? -0.58 * sin(t * 2 * .pi) : 0
    case .comet:
      lift = 0.96 + 0.8 * cos(a * 2)
      body.simdEulerAngles.z = -0.48 * side
    default: break
    }
  }

  /// The bee shows its landing point in advance. Once it dives it cannot steer.
  private func dive(after player: SIMD3<Float>, _ dt: Float) {
    dashTime += dt
    let p = GroundPoint(player.x, player.z)
    switch dash {
    case .aim:
      let t = min(1, dashTime / 0.8)
      lift = 0.16 + 2.3 * t * t * (3 - 2 * t)
      let near = simd_distance(p, home) < roam + 5 && abs(player.y - floor) < 3
      if t < 1 {
        origin = position
        let angle = Float(hops) * 2.4
        let delta = near ? p - home : GroundPoint(sin(angle), cos(angle)) * roam * 0.72
        target = home + delta * min(1, roam / max(0.01, simd_length(delta)))
        turn(towards: target - origin)
      }
      if dashTime >= 1.45 {
        dash = .rush
        dashTime = 0
      }
    case .rush:
      let t = min(1, dashTime / 0.54)
      position = origin + (target - origin) * (t * t * (3 - 2 * t))
      lift = 0.16 + 2.3 * (1 - t * t)
      body.simdEulerAngles.x = 0.46 * sin(t * .pi)
      if t == 1 {
        dash = .dizzy
        dashTime = 0
        hops += 1
      }
    case .dizzy:
      lift = 0.16 + 0.08 * sin(dashTime * 6)
      if dashTime >= 1.65 - 0.12 * Float(fullHealth - health) {
        dash = .aim
        dashTime = 0
      }
    }
  }

  private func hop(after player: SIMD3<Float>) {
    // A wounded chief grows restless and hops more often.
    let crab = kind == .sodaCrab
    let period: Float =
      crab ? 2 - 0.15 * Float(fullHealth - health) : kind == .sprout ? 0.88 : 1.2
    let t = clock.truncatingRemainder(dividingBy: period) / period
    let ground: Float = crab ? 0.55 : 0.5
    if t < ground {
      if airborne {
        airborne = false
        position = target
        // The whole ledge quivers when the crab comes down.
        if crab { impact = true }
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
      lift = (crab ? 2.1 : kind == .sprout ? 0.48 : 0.72) * 4 * u * (1 - u)
      squash = 1 + 0.2 * abs(1 - 2 * u)
    }
  }

  private func chooseHop(_ player: SIMD3<Float>) {
    origin = position
    let p = GroundPoint(player.x, player.z)
    let delta = p - position
    let awake = kind != .sprout && simd_distance(p, home) < roam + (chief ? 5 : 2.8) && abs(player.y - floor) < 2.2
    hops += 1
    let a = Float(hops) * 2.39996 + phase
    let step =
      awake && simd_length(delta) > 0.01
      ? simd_normalize(delta) * min(chief ? 2.6 : 1.15, simd_length(delta))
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
    let a = clock * (chief ? 0.94 : 0.55)
    let t = clock.truncatingRemainder(dividingBy: 4.4)
    // Spikes out, draw in, a window to stomp, then a shiver before they return.
    switch t {
    case ..<2: spike = 1
    case ..<2.3: spike = 1 - (t - 2) / 0.3
    case ..<4.2: spike = 0
    default: spike = (t - 4.2) / 0.2
    }
    // The drake circles while alight, then withdraws toward the middle to cool.
    let radius = chief ? 0.66 + 0.34 * cos((t - 1) * 2 * .pi / 4.4) : 1
    position = home + GroundPoint(sin(a), cos(a)) * (roam * radius)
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
      guard awake else {
        // With nobody to charge, waddle home instead of charging past it.
        // Waiting must not consume the warning time either.
        let back = home - position
        let distance = simd_length(back)
        if distance > 0.01 {
          position += back / distance * min(distance, 1.6 * dt)
          turn(towards: back)
        }
        squash = 1
        dashTime = 0
        return
      }
      let delta = p - position
      if simd_length(delta) > 0.01 {
        aim = simd_normalize(delta)
        turn(towards: delta)
      }
      squash = 1 - 0.06 * sin(dashTime * 24) * min(1, dashTime)
      let wound = 0.15 * Float(fullHealth - health)
      if dashTime > 1.1 - wound {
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
    let a = clock * 0.9
    position = home + GroundPoint(sin(a), cos(a)) * roam
    lift = 1.5 + 0.35 * sin(clock * 1.9)
    squash = 1 + 0.05 * sin(clock * 3.8)
    turn(towards: GroundPoint(cos(a), -sin(a)))
  }

  /// Half an orbit high above the court, then a low pass across its diameter.
  private func swoop() {
    let t = clock.truncatingRemainder(dividingBy: 5.6)
    let high = 2.7 + 0.3 * sin(clock * 1.9), low = 0.14 + 0.08 * sin(clock * 3)
    let ease = { (u: Float) in u * u * (3 - 2 * u) }
    if t < 2.8 {
      let a = Float.pi * ease(t / 2.8)
      position = home + GroundPoint(sin(a), cos(a)) * roam
      turn(towards: GroundPoint(cos(a), -sin(a)))
      lift = high
    } else {
      let u = min(1, max(0, (t - 3.4) / 1.6))
      position = home + GroundPoint(0, (2 * ease(u) - 1) * roam)
      // Turn toward the runway on descent and back to the orbit on ascent.
      body.simdEulerAngles.y = Float.pi / 2 * (max(0, t - 5) - max(0, 3.4 - t)) / 0.6
      let descent = min(1, (t - 2.8) / 0.6, (5.6 - t) / 0.6)
      lift = high + (low - high) * ease(descent)
    }
  }

  private func place() {
    node.simdPosition = position.at(floor)
    let wide = size / sqrt(max(0.2, squash))
    body.simdPosition.y = lift
    body.simdScale = .init(wide, size * squash, wide)
    shadow.simdScale = .init(size, 1, size) / (1 + lift * 0.4)
    shadow.simdPosition.y = 0.016
    if let left, let right {
      let flap: Float
      switch kind {
      case .honeyBee:
        flap = dash == .dizzy ? 0.08 * sin(clock * 6) : 0.48 * sin(clock * 32)
        // The shadow turns into a target on the ground for the last part of the climb.
        let warning = dash == .aim && dashTime >= 0.8 || dash == .rush
        shadow.simdPosition = warning ? (target - position).at(0.028) : .init(0, 0.016, 0)
        shadow.opacity = warning ? 0.72 : 0.21
        shadow.geometry?.firstMaterial?.diffuse.contents = warning ? Self.warning : Self.shade
        if warning { shadow.simdScale = .init(reach * 1.7, 1, reach * 1.7) }
      case .sodaCrab: flap = airborne ? 0.54 : 0.14 * sin(clock * 6)
      case .walrus: flap = dash == .rush ? 0.86 : 0.24 * sin(clock * 5)
      case .moonOwl: flap = lift > 1.2 ? 0.62 * sin(clock * 5.6) : 0.08 * sin(clock * 3)
      default: flap = 0
      }
      left.simdEulerAngles.z = -flap
      right.simdEulerAngles.z = flap
    }
    if let flame {
      flame.isHidden = !spiky
      flame.simdScale.y = spike * (1 + 0.09 * sin(clock * 18))
      flame.simdEulerAngles.z = 0.12 * sin(clock * 9)
    }
    if kind == .konpeito {
      // The tips recede into the core around their common centre.
      spikes?.simdScale = .init(repeating: 0.6 + 0.4 * spike)
      // Gold always means it is safe to stomp, as on the iron guards.
      shell.diffuse.contents = spiky ? Self.danger : Self.safe
      face?.simdScale.y = spiky ? 1 : 0.45
    }
  }
  private static let danger = tint(0x9a7bf0), safe = tint(0xffd24f)

  private static let warning = tint(0xff5234), shade = tint(0x483457)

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
      if kind == .walrus {
        dash = .aim
        dashTime = 0
        body.simdEulerAngles.z = 0
      } else if kind == .sodaCrab {
        // Restart grounded so changing the hop period cannot trigger a second wave.
        clock = 0
        airborne = false
        lift = 0
        impact = false
      }
      node.runAction(
        .repeat(.sequence([.fadeOpacity(to: 0.4, duration: 0.08), .fadeIn(duration: 0.08)]), count: 3))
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
    clock = max(0, phase)
    hops = 0
    airborne = false
    switch kind {
    case .moonOwl: lift = 2.7
    case .ghost: lift = 1.5
    case .honeyBee: lift = 0.16
    case .comet: lift = 1
    default: lift = 0
    }
    squash = 1
    spike = 1
    dash = .aim
    dashTime = 0
    aim = GroundPoint(0, 1)
    impact = false
    position = home
    origin = home
    target = home
    place()
  }
}
