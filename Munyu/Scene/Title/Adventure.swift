import SceneKit
import SwiftUI

struct Adventure: UIViewRepresentable {
  let stage: Stage.ID
  @Binding var quiet: Bool
  let enter: (Stage.ID) -> Void
  let stairs: () -> Void
  let exit: () -> Void

  func makeUIView(context: Context) -> IslandView {
    let view = IslandView(stage: .named(stage), muted: quiet)
    view.setup()
    view.toggleSound = { quiet.toggle() }
    view.stairs = stairs
    view.enter = enter
    view.exit = exit
    return view
  }
  func updateUIView(_ view: IslandView, context: Context) {
    view.setSound(muted: quiet)
  }
}

extension Footing {
  fileprivate var sound: Int {
    switch self {
    case .slime: return 2
    case .jelly, .pudding, .foam: return 1
    default: return 0
    }
  }
}

final class IslandView: SCNView, SCNSceneRendererDelegate {
  private let stage: Stage
  private let file = SaveFile.current
  private let world: CandyIsland
  private let hero = SCNNode(), cameraNode = SCNNode(), shadow = SCNNode()
  private let fx = Feedback.shared
  private let rider = PogoRider()
  private var enemies = [IslandFoe]()
  private lazy var boss = IronGuard(
    center: world.kingStart, path: .zero,
    height: world.arena.height, phase: 0, king: true)
  private var fighting = false
  /// The course's chief, kept apart from the enemies counted for the foes berry.
  private var chief: SweetFoe?
  private var chiefDot: UIView?
  /// Heart candies left by beaten enemies, with the floor they rest above.
  private var heartDrops = [(node: SCNNode, spot: GroundPoint, floor: Float)]()
  /// The course is won and the rider walks on, towards the warp hole.
  private var cleared = false
  /// The warp only takes a rider who walked into it, not one who landed on it.
  private var warpArmed = false
  /// Berries found on this run. They only count once taken home through the warp.
  private var carried = 0
  private var lives = 3
  private let hearts = UILabel()
  private let bossLabel = UILabel()
  private let result = UIView()
  private let resultTitle = UILabel(), resultMessage = UILabel()
  private var playTime: Float = 0
  private var grace: Float = 0
  private var knockback = GroundPoint.zero
  private var orbit = IslandCamera()
  private var dragStart = CGPoint.zero
  private var dragAxis: Axis?
  private var autoTurn = UserDefaults.standard.bool(forKey: "islandAutoTurn")
  private let recenter = UIButton(type: .system)
  private let enemyLabel = UILabel()
  private var link: CADisplayLink?
  private var previousTime: Double = 0
  private var position = GroundPoint.zero, velocity = GroundPoint.zero
  private var floorID: Int? = 0
  private var y: Float = 0, velocityY: Float = 0, heading: Float = .pi
  private var cameraHeight: Float = 0
  private var arenaWeight: Float = 0
  /// The last firm ground the rider stood on, away from its edge.
  private var checkpoint: (surface: Int, point: GroundPoint)?
  /// A long run on cake builds up speed.
  private var stride = IslandView.pace
  static let pace: Float = 5.65, sprint: Float = 8.2
  /// Eases the rider over a step instead of jerking up or down.
  private var stepEase: Float = 0
  /// Seconds since the rider began a press in midair.
  private var slam: Float?
  private var chain = JumpChain()
  private var wall = WallHold()
  /// Seconds until the stick takes over again after a wall kick.
  private var kickDrift: Float = 0
  /// Seconds into the somersault of a triple jump.
  private var flip: Float?
  private var bufferedUntil = -10.0
  private var held: Double?, landed = -10.0
  private var launched = -10.0
  private var launchDepth: Float = 0
  private var stickyStart: GroundPoint?
  private let strand = SCNNode(geometry: SCNSphere(radius: 1))
  private var phase = 0
  private var walk: Float = 0
  private var lastFootstep = -10.0
  private var broken = Set<Int>()
  private var score = 0
  private var leaving = false
  private let cover = UIView()
  private var hasRendered = false
  private let home = UIButton(type: .system)
  /// Every drop found: the king or the last berry is waiting.
  private var ready: Bool { score == stage.allDrops }
  private enum Outcome { case victory, gameOver }
  private var outcome: Outcome?
  private var complete: Bool { outcome != nil }
  private var hud: [UIView] {
    [stick, jump, scoreLabel, enemyLabel, hearts, tip, radar, sound, menu, recenter]
  }
  private var overview = false
  private var tipUntil: Double = 0
  private var lastSafeTime: Double = 0
  private var lastSurface = 0
  private var pressure = [Int: Float]()
  /// Pads still shaking after a jump pushed off them.
  private var aftershocks = [Int: (began: Double, strength: Float)]()
  private var movementTouch: UITouch?, jumpTouch: UITouch?, lookTouch: UITouch?
  private var move = GroundPoint.zero
  private let stick = UIView(), thumb = UIView(), jump = UIView()
  private let charge = CAShapeLayer()
  private let scoreLabel = UILabel(), tip = UILabel()
  private let sound = UIButton(type: .system), menu = UIButton(type: .system)
  private let replay = UIButton(type: .system), revival = UIButton(type: .system)
  private let stay = UIButton(type: .system)
  private var watchingAd = false
  private var tale: Tale?
  private var nextLine: Task<Feedback.Reading, Never>?
  private var page = 0
  private var pageTime: Float = 0, storyClock: Float = 0
  private var afterTale: (() -> Void)?
  private let storyPanel = StoryPanel()
  private let guide = JumpGuide()
  /// What the guide shows while the button is held.
  private(set) var flight: Flight?
  /// Actors that only appear in the story.
  private let cast = SCNNode()
  private var actor: IronGuard?
  private var portraitChief: SweetFoe?
  private var colour: CGFloat = 1
  private let radar = UIView(),
    pointer = UIImageView(image: UIImage(systemName: "location.north.fill"))
  private var markers = [UIView](), foeDots = [UIView]()
  private static let haze: (near: CGFloat, far: CGFloat, limit: Double) = (34, 140, 200)
  private let ink = tint(0x413551)
  var toggleSound: (() -> Void)?
  var stairs: (() -> Void)?
  var enter: ((Stage.ID) -> Void)?
  var exit: (() -> Void)?

  init(stage: Stage, muted: Bool = false) {
    self.stage = stage
    // Synthesize the first line while SceneKit builds the world.
    let arrival = Story.due(at: stage.id)
    tale = arrival
    if let first = arrival?.beats.first {
      nextLine = Feedback.prepareSpeech(first, muted: muted)
    }
    world = CandyIsland(stage)
    super.init(frame: .zero, options: nil)
    setSound(muted: muted)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// The first course keeps the keys it had when it was the only one.
  private func key(_ name: String) -> String { stage.id.rawValue + name }

  func setup() {
    isMultipleTouchEnabled = true
    antialiasingMode = .multisampling2X
    let theme = stage.theme
    backgroundColor = tint(theme.sky)
    let space = SCNScene()
    scene = space
    Bakery.light(space)
    space.background.contents = theme.backdrop
    space.fogColor = tint(theme.haze)
    space.fogStartDistance = Self.haze.near
    space.fogEndDistance = Self.haze.far
    let root = space.rootNode
    root.addChildNode(world.root)
    strand.isHidden = true
    strand.geometry?.firstMaterial?.diffuse.contents = tint(0x5fdf9a)
    strand.geometry?.firstMaterial?.specular.contents = UIColor.white
    root.addChildNode(strand)
    root.addChildNode(hero)
    hero.addChildNode(rider.node)
    rider.node.simdScale = .init(repeating: 0.89)
    for (i, spot) in stage.foes.enumerated() {
      let enemy = spot.spawn(
        height: world.surfaces[spot.surface].height, phase: i == 0 ? -1.2 : Float(i) * 1.8)
      enemies.append(enemy)
      root.addChildNode(enemy.node)
    }
    if let spec = stage.chief {
      let big = spec.spawn(on: world.surfaces[spec.surface])
      chief = big
      root.addChildNode(big.node)
    }
    if stage.goal == .king { root.addChildNode(boss.node) }
    let disc = SCNCylinder(radius: 0.56, height: 0.012)
    disc.firstMaterial?.lightingModel = .constant
    disc.firstMaterial?.diffuse.contents = tint(0x543554)
    shadow.castsShadow = false
    shadow.geometry = disc
    root.addChildNode(shadow)
    for ambient in [true, false] {
      let sun = SCNNode()
      let light = SCNLight()
      light.type = ambient ? .ambient : .directional
      light.intensity = (ambient ? 407 : 846) * theme.brightness
      light.color = tint(ambient ? theme.shade : theme.sun)
      if !ambient {
        light.castsShadow = true
        light.shadowColor = tint(0x392354).withAlphaComponent(0.37)
        light.shadowMapSize = CGSize(width: 1536, height: 1536)
        light.shadowRadius = 3
        light.shadowSampleCount = 6
        light.shadowBias = 0.035
        light.automaticallyAdjustsShadowProjection = true
        light.maximumShadowDistance = 30
      }
      sun.light = light
      sun.position = SCNVector3(-4, 8, 5)
      sun.look(at: SCNVector3Zero)
      root.addChildNode(sun)
    }
    let rim = SCNNode()
    rim.light = SCNLight()
    rim.light?.type = .directional
    rim.light?.color = tint(0xffdef0)
    rim.light?.intensity = 310
    rim.simdPosition = .init(3, 4, -7)
    rim.look(at: SCNVector3Zero)
    root.addChildNode(rim)
    cameraNode.camera = SCNCamera()
    cameraNode.camera?.zNear = 0.2
    cameraNode.camera?.zFar = Self.haze.limit
    root.addChildNode(cameraNode)
    pointOfView = cameraNode
    position = world.spawn
    y = world.surfaces[0].height
    cameraHeight = y
    buildControls()
    restoreRun()
    root.addChildNode(cast)
    root.addChildNode(guide.node)
    colour = stage.id == .hub ? Story.colour() : 1
    storyPanel.isHidden = true
    storyPanel.advance = { [weak self] in self?.turnPage() }
    storyPanel.skip = { [weak self] in self?.endTale() }
    addSubview(storyPanel)
    cover.backgroundColor = tint(theme.haze)
    addSubview(cover)
    if let tale { tellStory(tale) }
    tintWorld(0)
    animate(CACurrentMediaTime(), 0, travel: 0)
    camera(0)
    delegate = self
    setNeedsDisplay()
    NotificationCenter.default.addObserver(
      self, selector: #selector(pauseInput), name: UIApplication.willResignActiveNotification,
      object: nil)
  }

  /// Keep the destination's fog colour over the view until SceneKit has drawn
  /// the opening shot. Before that, the Metal surface may still be black.
  nonisolated func renderer(
    _ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.hasRendered, self.window != nil, !self.bounds.isEmpty else { return }
      self.hasRendered = true
      self.delegate = nil
      self.cover.isUserInteractionEnabled = false
      UIView.animate(withDuration: 0.5) { self.cover.alpha = 0 }
      if self.tale != nil { self.readPage() } else { self.greet() }
    }
  }

  /// Tells whatever is due here, then hands over the controls.
  private func tellStory(_ due: Tale?) {
    if !complete, let due {
      play(due) { [weak self] in
        guard let self else { return }
        self.tellStory(Story.due(at: self.stage.id))
      }
    } else {
      greet()
    }
  }

  private var hint: String {
    if stage.id == .hub { return Story.errand() }
    return ready ? goalHint : stage.intro
  }

  private func greet() {
    if !complete {
      say(hint, seconds: 4)
      DispatchQueue.main.asyncAfter(deadline: .now() + 4.1) { [weak self] in
        guard let self, !self.complete, !self.overview, self.tale == nil, self.tipUntil < CACurrentMediaTime(),
          self.window != nil
        else { return }
        if let spec = self.stage.chief, self.chief?.defeated == false {
          self.say("紫の点は中ボス「\(spec.name)」！ 倒してむにゅの実を手に入れよう", seconds: 5)
        } else if self.stage.isCourse {
          self.say("むにゅの実は4つ！ ゴール・敵の全滅・中ボス・隠しルート", seconds: 5)
        } else {
          self.say("走りながら着地に合わせてジャンプを3回！ 3段ジャンプになるよ", seconds: 5)
        }
      }
    }
  }

  private var goalHint: String {
    switch stage.id {
    case .island: return "風車の前でカチコチ王を倒そう！"
    case .ice: return "全ゲート通過！ ふもとのむにゅの実へ滑ろう"
    case .night: return "天空城でカチコチ王と決着だ！"
    case .jelly: return "滝のてっぺんにむにゅの実が現れた！"
    case .chocolate: return "封印が解けた！ 火口にむにゅの実が現れたよ"
    case .hub: return stage.intro
    }
  }

  /// Fades out before the next course is built, which takes a moment.
  private func travel(to id: Stage.ID) {
    fade(to: Stage.named(id).theme.haze) { $0.enter?(id) }
  }

  private func fade(to colour: Int, then: @escaping (IslandView) -> Void) {
    guard !leaving else { return }
    leaving = true
    pauseInput()
    cover.backgroundColor = tint(colour)
    bringSubviewToFront(cover)
    UIView.animate(withDuration: 0.35) {
      self.cover.alpha = 1
    } completion: { _ in
      then(self)
    }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    link?.invalidate()
    if window != nil {
      previousTime = 0
      if !hasRendered { setNeedsDisplay() }
      let timer = CADisplayLink(target: self, selector: #selector(tick))
      timer.preferredFramesPerSecond = 60
      timer.add(to: .main, forMode: .common)
      link = timer
    } else {
      pauseInput()
    }
  }

  private func buildControls() {
    for v in hud + [bossLabel, replay, home, revival, stay] {
      addSubview(v)
      v.isUserInteractionEnabled = v is UIButton
      v.backgroundColor = .white.withAlphaComponent(0.88)
      v.layer.cornerRadius = 21
      v.layer.shadowColor = ink.cgColor
      v.layer.shadowOffset = CGSize(width: 0, height: 3)
      v.layer.shadowOpacity = 0.13
      v.layer.shadowRadius = 4
      if v is UILabel {
        // A label paints its own background square; the layer keeps the corners round.
        v.backgroundColor = .clear
        v.layer.backgroundColor = UIColor.white.withAlphaComponent(0.88).cgColor
      }
    }
    stick.backgroundColor = ink.withAlphaComponent(0.24)
    stick.layer.borderColor = UIColor.white.withAlphaComponent(0.88).cgColor
    stick.layer.borderWidth = 2
    thumb.backgroundColor = .white.withAlphaComponent(0.92)
    thumb.layer.cornerRadius = 23
    stick.addSubview(thumb)
    jump.backgroundColor = tint(0xf56d95)
    jump.layer.borderWidth = 3
    jump.layer.borderColor = UIColor.white.cgColor
    charge.fillColor = UIColor.clear.cgColor
    charge.strokeColor = tint(0xffe567).cgColor
    charge.lineWidth = 6
    charge.strokeEnd = 0
    charge.lineCap = .round
    jump.layer.addSublayer(charge)
    let title = UILabel()
    title.text = "↑\nジャンプ"
    title.numberOfLines = 2
    title.textAlignment = .center
    title.textColor = .white
    title.font = .boldSystemFont(ofSize: 16)
    jump.addSubview(title)
    scoreLabel.font = .systemFont(ofSize: 16, weight: .heavy)
    scoreLabel.adjustsFontSizeToFitWidth = true
    scoreLabel.textAlignment = .center
    scoreLabel.textColor = ink
    tip.textAlignment = .center
    tip.font = .boldSystemFont(ofSize: 14)
    tip.textColor = ink
    tip.adjustsFontSizeToFitWidth = true
    tip.minimumScaleFactor = 0.68
    enemyLabel.font = .systemFont(ofSize: 13, weight: .bold)
    enemyLabel.textColor = ink
    hearts.font = .systemFont(ofSize: 22, weight: .bold)
    hearts.textAlignment = .center
    hearts.textColor = tint(0xe32f56)
    bossLabel.layer.backgroundColor = tint(0x35223e).withAlphaComponent(0.96).cgColor
    bossLabel.textColor = tint(0xffdb75)
    bossLabel.textAlignment = .center
    bossLabel.font = .boldSystemFont(ofSize: 15)
    bossLabel.layer.cornerRadius = 15
    bossLabel.isHidden = true
    enemyLabel.textAlignment = .center
    enemyLabel.layer.cornerRadius = 15
    recenter.setImage(UIImage(systemName: "camera.rotate.fill"), for: .normal)
    recenter.accessibilityLabel = "進行方向にカメラを戻す"
    recenter.addAction(UIAction { [weak self] _ in self?.orbit.recenter() }, for: .touchUpInside)
    for button in [sound, menu, recenter, replay, home, revival, stay] { button.tintColor = ink }
    sound.addAction(UIAction { [weak self] _ in self?.toggleSound?() }, for: .touchUpInside)
    menu.setImage(UIImage(systemName: "ellipsis"), for: .normal)
    menu.accessibilityLabel = "メニュー"
    menu.showsMenuAsPrimaryAction = true
    configureMenu()
    home.setTitle("お城の広場へ", for: .normal)
    home.titleLabel?.font = .boldSystemFont(ofSize: 17)
    home.backgroundColor = tint(0xffdb75)
    home.addAction(
      UIAction { [weak self] _ in
        guard let self else { return }
        // A won course goes home through the warp hole, swirling.
        if outcome == .victory || cleared { warpHome() } else { travel(to: .hub) }
      }, for: .touchUpInside)
    stay.setTitle("ワープホールまで歩く", for: .normal)
    stay.titleLabel?.font = .boldSystemFont(ofSize: 17)
    stay.backgroundColor = .white
    stay.isHidden = true
    stay.addAction(UIAction { [weak self] _ in self?.walkOn() }, for: .touchUpInside)
    replay.titleLabel?.font = .boldSystemFont(ofSize: 17)
    replay.isHidden = true
    replay.addAction(UIAction { [weak self] _ in self?.restart() }, for: .touchUpInside)
    revival.titleLabel?.font = .boldSystemFont(ofSize: 18)
    revival.backgroundColor = tint(0xffdb75)
    revival.isHidden = true
    revival.addAction(UIAction { [weak self] _ in self?.watchAdToRevive() }, for: .touchUpInside)
    configureRadar()
    result.backgroundColor = tint(0x221c38).withAlphaComponent(0.66)
    result.isHidden = true
    addSubview(result)
    result.addSubview(resultTitle)
    result.addSubview(resultMessage)
    result.addSubview(replay)
    result.addSubview(home)
    result.addSubview(revival)
    result.addSubview(stay)
    for label in [resultTitle, resultMessage] {
      label.textColor = .white
      label.textAlignment = .center
      label.adjustsFontSizeToFitWidth = true
    }
    resultMessage.numberOfLines = 2
    resultTitle.font = .systemFont(ofSize: 34, weight: .heavy)
    resultMessage.font = .boldSystemFont(ofSize: 16)
    replay.backgroundColor = .white
  }

  private func configureMenu() {
    var actions = [
      UIAction(title: stage.id == .hub ? "つぎの目的" : "このコースの遊び方", image: UIImage(systemName: "flag")) { [weak self] _ in
        guard let self else { return }
        say(hint, seconds: 6)
      },
      UIAction(title: "コース全体の表示切り替え", image: UIImage(systemName: "map")) { [weak self] _ in
        self?.toggleMap()
      },
      UIAction(title: "操作方法", image: UIImage(systemName: "hand.draw")) { [weak self] _ in
        self?.say("左で移動・右長押しで大ジャンプ・空中で押すとむにゅプレス", seconds: 7)
      },
      UIAction(title: "ジャンプの技", image: UIImage(systemName: "figure.jumprope")) { [weak self] _ in
        self?.say("走って着地のたびにポン・ポン・ポン！で3段ジャンプ・壁に触れてもう一度で壁キック", seconds: 8)
      },
      UIAction(title: "敵の倒し方", image: UIImage(systemName: "crown")) { [weak self] _ in
        guard let self else { return }
        say(stage.enemyGuide, seconds: 7)
      },
      UIAction(
        title: "進行方向へ自動回転", image: UIImage(systemName: "camera"), state: autoTurn ? .on : .off
      ) { [weak self] _ in
        guard let self else { return }
        autoTurn.toggle()
        UserDefaults.standard.set(autoTurn, forKey: "islandAutoTurn")
        if autoTurn { orbit.recenter() } else { orbit.beginDrag() }
        configureMenu()
      },
      UIAction(title: "スタート地点に戻る", image: UIImage(systemName: "arrow.uturn.backward")) { [weak self] _ in
        self?.respawn()
      },
      UIAction(title: "階段で遊ぶ", image: UIImage(systemName: "stairs")) { [weak self] _ in
        self?.stairs?()
      },
    ]
    actions.insert(
      UIAction(title: "おはなしを見る", image: UIImage(systemName: "book")) { [weak self] _ in
        self?.retell()
      }, at: 1)
    // The menu is taller than a phone held sideways, so the ways out come first.
    actions.insert(
      UIAction(title: "セーブデータを選ぶ", image: UIImage(systemName: "square.stack")) { [weak self] _ in
        self?.fade(to: 0x8fdcff) { $0.exit?() }
      }, at: 0)
    if stage.id != .hub {
      actions.insert(
        UIAction(title: "お城の広場へ", image: UIImage(systemName: "house")) { [weak self] _ in
          guard let self else { return }
          // A cleared course is left through the warp, with its berries.
          if cleared { warpHome() } else { travel(to: .hub) }
        }, at: 0)
    }
    menu.menu = UIMenu(children: actions)
  }
  private func configureRadar() {
    radar.isUserInteractionEnabled = true
    radar.isAccessibilityElement = true
    radar.accessibilityTraits = .button
    radar.accessibilityLabel = "コースを見渡す"
    radar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleMap)))
    radar.backgroundColor = ink.withAlphaComponent(0.50)
    radar.layer.cornerRadius = 46
    for i in world.surfaces.indices {
      let s = world.surfaces[i]
      let patch = UIView()
      let size = CGFloat(s.radius) * 2 * world.mapScale
      patch.frame = CGRect(x: 0, y: 0, width: size, height: s.bridge ? 3 : size)
      patch.layer.cornerRadius = s.bridge ? 2 : size / 2
      patch.center = mapPoint(s.center)
      patch.backgroundColor = UIColor.white.withAlphaComponent(s.candy != nil ? 0.7 : 0.32)
      radar.addSubview(patch)
    }
    // Wide land would make the last enemy hard to find.
    for spot in stage.foes {
      let dot = UIView(frame: CGRect(x: 0, y: 0, width: 4, height: 4))
      dot.layer.cornerRadius = 2
      dot.backgroundColor = tint(0xff4d6d)
      dot.center = mapPoint(spot.center)
      radar.addSubview(dot)
      foeDots.append(dot)
    }
    if let spec = stage.chief {
      let dot = UIView(frame: CGRect(x: 0, y: 0, width: 9, height: 9))
      dot.layer.cornerRadius = 4.5
      dot.backgroundColor = tint(0xb04dff)
      dot.layer.borderColor = tint(0xffd24f).cgColor
      dot.layer.borderWidth = 1.5
      dot.center = mapPoint(spec.center)
      radar.addSubview(dot)
      chiefDot = dot
    }
    for key in world.dropSpots + (stage.isCourse ? [stage.summit] : []) {
      let marker = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 8))
      marker.layer.cornerRadius = 4
      marker.backgroundColor = key == stage.summit ? tint(0xff6b8b) : tint(0xffda24)
      marker.layer.borderColor = UIColor.white.cgColor
      marker.layer.borderWidth = 1
      marker.center = mapPoint(world.surfaces[key].center)
      markers.append(marker)
      radar.addSubview(marker)
    }
    pointer.bounds = CGRect(x: 0, y: 0, width: 13, height: 13)
    pointer.tintColor = .white
    pointer.layer.shadowColor = UIColor.black.cgColor
    pointer.layer.shadowOpacity = 0.6
    pointer.layer.shadowRadius = 1
    pointer.layer.shadowOffset = .zero
    radar.addSubview(pointer)
  }

  func setSound(muted: Bool) {
    fx.quiet = muted
    sound.setImage(
      UIImage(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill"), for: .normal)
    sound.accessibilityLabel = muted ? "音をオン" : "音をオフ"
  }

  private func mapPoint(_ v: GroundPoint) -> CGPoint {
    let relative = v - world.mapCenter
    return CGPoint(
      x: 46 + CGFloat(relative.x) * world.mapScale, y: 46 + CGFloat(relative.y) * world.mapScale)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let area = bounds.inset(by: safeAreaInsets)
    let top = max(area.minY, 6) + 6
    let compact = area.height < 354
    let inset = min(128, max(86, area.width * 0.126))
    let row = area.maxY - min(118, max(76, area.height * 0.227))
    hearts.frame = CGRect(x: area.minX + 14, y: top, width: 132, height: 42)
    scoreLabel.frame = CGRect(x: area.minX + 14, y: top + 47, width: 132, height: 32)
    scoreLabel.layer.cornerRadius = 16
    enemyLabel.frame = CGRect(x: area.minX + 14, y: top + 84, width: 132, height: 30)
    bossLabel.frame = CGRect(x: area.midX - 100, y: top + 46, width: 200, height: 30)
    // Position the camera button within the right thumb's arc, outside
    // the padded jump hit area, regardless of which edge has the cutout.
    recenter.frame = CGRect(x: area.maxX - inset - 115, y: row - 80, width: 46, height: 46)
    sound.frame = CGRect(x: area.maxX - 106, y: top, width: 42, height: 42)
    menu.frame = CGRect(x: area.maxX - 56, y: top, width: 42, height: 42)
    radar.bounds = CGRect(x: 0, y: 0, width: 92, height: 92)
    radar.center = CGPoint(x: area.maxX - 60, y: top + (compact ? 86 : 96))
    radar.transform = compact ? CGAffineTransform(scaleX: 0.76, y: 0.76) : .identity
    stick.bounds = CGRect(x: 0, y: 0, width: 120, height: 120)
    stick.center = CGPoint(x: area.minX + inset, y: row)
    stick.layer.cornerRadius = 60
    thumb.bounds = CGRect(x: 0, y: 0, width: 46, height: 46)
    thumb.center = CGPoint(x: 60 + CGFloat(move.x) * 38, y: 60 + CGFloat(move.y) * 38)
    jump.bounds = CGRect(x: 0, y: 0, width: 98, height: 98)
    jump.center = CGPoint(x: area.maxX - inset, y: row)
    jump.layer.cornerRadius = 49
    jump.subviews.first?.frame = jump.bounds
    charge.path =
      UIBezierPath(
        arcCenter: CGPoint(x: 49, y: 49), radius: 53, startAngle: -CGFloat.pi / 2,
        endAngle: 1.5 * .pi, clockwise: true
      ).cgPath
    let vertical = area.width < 520
    let w = min(366, max(0, area.width - (vertical ? 22 : 286)))
    tip.frame = CGRect(
      x: area.midX - w / 2 + (vertical ? 0 : 22), y: vertical ? row - 128 : top + 1, width: w,
      height: 39)
    result.frame = bounds
    resultTitle.frame = CGRect(
      x: area.minX + 20, y: area.midY - 90, width: area.width - 40, height: 50)
    resultMessage.frame = CGRect(
      x: area.minX + 20, y: area.midY - 42, width: area.width - 40, height: 48)
    revival.frame = CGRect(x: area.midX - 200, y: area.midY + 14, width: 400, height: 54)
    stay.frame = CGRect(x: area.midX - 200, y: area.midY + 14, width: 400, height: 52)
    let buttons = area.midY + 80
    home.frame =
      outcome == .victory
      ? CGRect(x: area.midX - 200, y: buttons, width: 400, height: 52)
      : CGRect(x: area.midX - 200, y: buttons, width: 192, height: 52)
    replay.frame = CGRect(x: area.midX + 8, y: buttons, width: 192, height: 52)
    cover.frame = bounds
    storyPanel.frame = bounds
    updateProjection()
  }

  private func updateProjection() {
    guard bounds.width > 0, bounds.height > 0, let camera = cameraNode.camera else { return }
    // Shift the frame down optically. A level optical axis keeps the horizon
    // steady while leaving room for the rider's feet and the next platform.
    let lens = SCNCamera()
    lens.fieldOfView = bounds.width < bounds.height ? 60 : 54
    lens.zNear = camera.zNear
    lens.zFar = camera.zFar
    var projection = lens.projectionTransform(withViewportSize: bounds.size)
    if !overview && tale == nil { projection.m32 = 0.46 * projection.m34 }
    camera.projectionTransform = projection
  }

  @objc private func toggleMap() {
    if complete || leaving || tale != nil { return }
    pauseInput()
    overview.toggle()
    stick.isHidden = overview
    jump.isHidden = overview
    recenter.isHidden = overview
    radar.accessibilityLabel = overview ? "冒険に戻る" : "コースを見渡す"
    scene?.fogStartDistance = overview ? 105 * max(1, CGFloat(world.extent) / 31) : Self.haze.near
    scene?.fogEndDistance = overview ? 145 * max(1, CGFloat(world.extent) / 31) : Self.haze.far
    cameraNode.camera?.zFar = overview ? 260 * max(1, Double(world.extent) / 31) : Self.haze.limit
    updateProjection()
    if overview {
      world.showOverview()
      say("ミニマップをもう一度タップで戻る", seconds: .infinity)
    } else {
      tipUntil = 0
    }
  }

  private func say(_ text: String, seconds: Double = 2.3) {
    tip.text = "  " + text + "  "
    tipUntil = CACurrentMediaTime() + seconds
    tip.isHidden = false
  }

  private func updateProgress() {
    file.store.set(score, forKey: key("Dew"))
    file.stamp()
    scoreLabel.text =
      stage.isCourse
      ? "\(stage.objective)   \(score.nonzeroBitCount) / \(stage.drops.count)"
      : "むにゅの実 \(BerryBook.total()) / \(BerryBook.limit)"
    for i in world.drops.indices {
      let found = score & (1 << i) != 0
      markers[i].isHidden = found
      world.drops[i].isHidden = found
    }
    guard stage.isCourse else { return }
    boss.node.isHidden = !ready
    world.goalBerry.isHidden = !ready || cleared
    markers.last?.backgroundColor = ready ? tint(0x3cff88) : tint(0xff6b8b)
  }

  private func completeObjective(_ i: Int) {
    guard score & (1 << i) == 0 else { return }
    let s = world.surfaces[world.dropSpots[i]]
    score |= 1 << i
    updateProgress()
    spray(.init(1, 0.83, 0.09), at: s.center.at(s.height + 1), shards: false)
    if s.candy != .wax { fx.play(1, 3) }
    let left = stage.drops.count - score.nonzeroBitCount
    say(left == 0 ? goalHint : "\(stage.objective) あと\(left)つ！ 地図の金色の点を目指そう")
  }

  private func collect() {
    for (i, key) in world.dropSpots.enumerated() where score & (1 << i) == 0 {
      let s = world.surfaces[key]
      let delta = position - s.center
      switch stage.id {
      case .ice:
        if abs(delta.x) < 2.35 && abs(delta.y) < 0.62 && y >= s.height - 0.3 && y < s.height + 2.65 {
          completeObjective(i)
        }
      case .island, .night:
        if simd_length(delta) < 1.01 && y >= s.height - 0.24 && y < s.height + 1.7 {
          completeObjective(i)
        }
      case .jelly, .chocolate, .hub: break  // Landing, not proximity, activates a pad.
      }
    }
    collectBerries()
    visitPaintings()
    if stage.isCourse && floorID == stage.summit && !ready && CACurrentMediaTime() > tipUntil {
      say("ここがゴール。\(stage.objective)はあと\(stage.drops.count - score.nonzeroBitCount)つ必要だよ")
    }
  }

  private func touches(_ berry: SCNNode, over key: Int) -> Bool {
    let s = world.surfaces[key]
    return berry.parent != nil && !berry.isHidden && simd_distance(position, s.center) < 1.05
      && y >= s.height - 0.3 && y < s.height + 1.9
  }

  private func collectBerries() {
    if let key = stage.secret, touches(world.secretBerry, over: key) {
      world.secretBerry.removeFromParentNode()
      win(.secret, "隠れたむにゅの実を見つけた！")
    }
    if world.chiefBerry.parent != nil, let spec = stage.chief {
      let p = world.chiefBerry.simdPosition
      let floor = world.surfaces[spec.surface].height
      if simd_distance(position, GroundPoint(p.x, p.z)) < 1.2 && y >= floor - 0.3 && y < floor + 2.2 {
        world.chiefBerry.removeFromParentNode()
        win(.chief, "\(spec.name)のむにゅの実をゲット！")
      }
    }
    collectHearts()
    enterWarp()
    if stage.goal == .berry && ready && !cleared && touches(world.goalBerry, over: stage.summit) {
      world.goalBerry.isHidden = true
      fx.play(1, 3)
      finish(.victory)
    }
  }

  /// Holds a berry for this run. Returns true when it is new to the save file.
  @discardableResult
  private func carry(_ berry: BerryBook.Berry) -> Bool {
    let bit = 1 << berry.rawValue
    guard carried & bit == 0, !BerryBook.has(berry, stage.id, in: file.store) else { return false }
    carried |= bit
    file.store.set(carried, forKey: key("Carried"))
    return true
  }

  private func holds(_ berry: BerryBook.Berry) -> Bool {
    carried & (1 << berry.rawValue) != 0 || BerryBook.has(berry, stage.id, in: file.store)
  }

  /// Found berries in this course: ones taken home and ones still carried.
  private var berryRow: String {
    BerryBook.Berry.allCases.map { holds($0) ? "🍓" : "○" }.joined()
  }

  /// Only a cleared course that is left through the warp keeps its berries.
  private func bankBerries() {
    for berry in BerryBook.Berry.allCases where carried & (1 << berry.rawValue) != 0 {
      BerryBook.award(berry, stage.id, in: file.store)
    }
    carried = 0
    file.store.set(0, forKey: key("Carried"))
  }

  private func win(_ berry: BerryBook.Berry, _ text: String) {
    guard carry(berry) else { return }
    fx.play(1, 3)
    world.celebrateBerry(at: position.at(y + 1.9))
    spray(.init(1, 0.34, 0.48), at: position.at(y + 1.2), shards: false)
    say("🍓 " + text + " クリアしてワープで持ち帰ろう", seconds: 3.8)
    updateCombat()
  }

  private func visitPaintings() {
    for portal in stage.paintings where simd_distance(position, portal.center) < 0.95 && y < 2.8 {
      let target = Stage.named(portal.stage)
      let missing = target.price - BerryBook.total()
      if missing <= 0 {
        // The fade stops the previous gesture, so play the portal sound after it starts.
        travel(to: portal.stage)
        fx.play(1, 3)
      } else {
        // The sheet is still stiff and bounces the rider back.
        knockback = GroundPoint(sin(portal.angle), cos(portal.angle)) * 7
        velocity = .zero
        fx.play(1, 2)
        say("「\(target.name)」はむにゅの実があと\(missing)つで開くよ")
      }
    }
  }

  private func restoreRun() {
    let defaults = file.store
    score = defaults.integer(forKey: key("Dew")) & stage.allDrops
    lives = min(3, max(0, defaults.object(forKey: key("Lives")) as? Int ?? 3))
    let defeated = defaults.integer(forKey: key("Guards"))
    let king = ready ? (defaults.object(forKey: key("King")) as? Int ?? 3) : 3
    // A finished run starts over the next time the rider jumps in.
    let fresh = lives == 0 || king == 0
    carried = defaults.integer(forKey: key("Carried")) & 0b1111
    if fresh && king == 0 {
      // The course was cleared but the walk to the warp was cut short,
      // by the app closing or by leaving through the save files.
      bankBerries()
    } else if fresh {
      carried = 0
    }
    defaults.set(carried, forKey: key("Carried"))
    if holds(.secret) { world.secretBerry.removeFromParentNode() }
    if fresh {
      score = 0
      lives = 3
    }
    for (i, guardNode) in enemies.enumerated() {
      guardNode.reset(remaining: fresh || defeated & (1 << i) == 0 ? .max : 0)
    }
    if stage.id == .chocolate {
      for (i, key) in world.dropSpots.enumerated() where score & (1 << i) != 0 {
        broken.insert(key)
        world.replaceWax(key, cracked: true)
      }
    }
    boss.reset(remaining: fresh ? 3 : king)
    if let chief {
      let saved = defaults.object(forKey: key("Chief")) as? Int ?? .max
      chief.reset(remaining: fresh ? .max : saved)
      if chief.defeated { dropChiefBerry(from: chief, at: chief.position) }
    }
    updateProgress()
    updateCombat()
  }

  private func updateCombat() {
    let defaults = file.store
    var mask = 0
    for (i, guardNode) in enemies.enumerated() where guardNode.defeated { mask |= 1 << i }
    for (dot, foe) in zip(foeDots, enemies) { dot.isHidden = foe.defeated }
    defaults.set(mask, forKey: key("Guards"))
    defaults.set(lives, forKey: key("Lives"))
    defaults.set(outcome == .victory || cleared ? 0 : boss.health, forKey: key("King"))
    if let chief { defaults.set(chief.health, forKey: key("Chief")) }
    chiefDot?.isHidden = chief?.defeated ?? true
    let shown = min(3, max(0, lives))
    hearts.text = String(repeating: "♥ ", count: shown) + String(repeating: "♡ ", count: 3 - shown)
    hearts.accessibilityLabel = "残りライフ \(lives)"
    enemyLabel.isHidden = !stage.isCourse
    enemyLabel.text = "敵 \(mask.nonzeroBitCount)/\(enemies.count)   \(berryRow)"
    bossLabel.text =
      "カチコチ王   " + String(repeating: "◆", count: boss.health)
      + String(repeating: "◇", count: 3 - boss.health)
    bossLabel.accessibilityLabel = "カチコチ王 残り\(boss.health)"
  }

  private func finish(_ state: Outcome) {
    outcome = state
    resetTricks()
    pauseInput()
    for control in hud { control.isHidden = true }
    bossLabel.isHidden = true
    velocity = .zero
    velocityY = 0
    grace = 0
    let won = state == .victory
    if !won {
      hearts.isHidden = false
      rider.tumble()
      // Retry the ad set-up if it failed at launch, e.g. while offline.
      AdsBootstrap.shared.start()
    }
    let first = won && carry(.goal)
    if first { world.celebrateBerry(at: position.at(y + 1.9)) }
    world.setWindmillRunning(won)
    if won { world.openWarp(at: world.finish, height: world.arena.height) }
    updateCombat()
    for control in hud where control !== hearts || won { control.isHidden = true }
    resultTitle.text = won ? (first ? "むにゅの実をゲット！" : "ステージクリア！") : "ゲームオーバー"
    resultMessage.text =
      won
      ? "\(stage.name)　\(berryRow)　　ワープで帰るとむにゅの実を持ち帰れるよ\n\(Story.aftermath(stage.id))"
      : "\(stage.objective) \(score.nonzeroBitCount) / \(stage.drops.count)　　やっつけた敵 \(enemies.filter{$0.defeated}.count) / \(enemies.count)"
    replay.setTitle("最初からやり直す", for: .normal)
    // Starting over would drop the berries, which only the warp takes home.
    replay.isHidden = won || cleared
    if cleared { home.setTitle("ワープでお城へ", for: .normal) }
    revival.isHidden = won
    stay.isHidden = !won
    home.setTitle(won ? "ワープでお城へ" : "お城の広場へ", for: .normal)
    home.backgroundColor = won ? tint(0xffdb75) : .white
    updateRevival()
    setNeedsLayout()
    tipUntil = 0
    result.isHidden = false
    result.alpha = 0
    let delay = won ? 0.85 : 0.55
    UIView.animate(withDuration: 0.4, delay: delay, options: []) {
      self.result.alpha = 1
      self.hearts.alpha = 0
    }
    if won && fighting {
      velocityY = 3.5
      lastSurface = stage.summit
      spray(.init(1, 0.76, 0.19), at: boss.position.at(boss.top), shards: false)
      spray(
        .init(1, 0.47, 0.61), at: (world.finish + GroundPoint(0, -3.22)).at(boss.base + 3.25),
        shards: false)
    }
  }

  private func updateRevival() {
    guard outcome == .gameOver else {
      // Buttons disabled while an ad played must work again once the run goes on.
      for button in [replay, home] where !button.isEnabled { button.isEnabled = true }
      return
    }
    let ready = RewardedAdManager.shared.isReady && !watchingAd
    let title = ready || watchingAd ? "▶ 広告を見て続きから" : "広告を準備中…"
    if revival.title(for: .normal) != title { revival.setTitle(title, for: .normal) }
    revival.isEnabled = ready
    revival.alpha = ready ? 1 : 0.55
    for button in [replay, home] { button.isEnabled = !watchingAd }
  }

  private func watchAdToRevive() {
    guard outcome == .gameOver, !watchingAd else { return }
    // Set the flag first: the ad may report back before show returns.
    watchingAd = true
    let shown = RewardedAdManager.shared.show { [weak self] earned in
      guard let self else { return }
      watchingAd = false
      if earned {
        revive()
      } else {
        resultMessage.text = "広告を最後まで見ると、続きから遊べるよ"
      }
    }
    if !shown { watchingAd = false }
    updateRevival()
  }

  /// Carries on with full hearts where the run ended. Drops, beaten enemies
  /// and the cracks in the crown all stay.
  private func revive() {
    guard outcome == .gameOver else { return }
    outcome = nil
    result.isHidden = true
    hearts.alpha = 1
    rider.reset()
    for control in hud { control.isHidden = false }
    lives = 3
    fighting = false
    bossLabel.isHidden = true
    boss.calm()
    updateCombat()
    updateProgress()
    respawn(at: checkpoint)
    grace = 2.5
    say("ハートが全回復！ 続きからがんばろう")
  }

  private func restart() {
    score = 0
    outcome = nil
    result.isHidden = true
    hearts.alpha = 1
    rider.reset()
    for control in hud { control.isHidden = false }
    lives = 3
    fighting = false
    bossLabel.isHidden = true
    boss.reset(remaining: 3)
    world.setWindmillRunning(false)
    for key in broken { world.replaceWax(key, cracked: false) }
    broken.removeAll()
    playTime = 0
    for enemy in enemies { enemy.reset(remaining: .max) }
    chief?.reset(remaining: .max)
    world.chiefBerry.removeFromParentNode()
    for drop in heartDrops { drop.node.removeFromParentNode() }
    heartDrops.removeAll()
    cleared = false
    warpArmed = false
    if !BerryBook.has(.secret, stage.id, in: file.store) { world.restoreSecretBerry() }
    carried = 0
    file.store.set(0, forKey: key("Carried"))
    world.warp.removeAllActions()
    world.warp.removeFromParentNode()
    for child in world.warp.childNodes { child.removeFromParentNode() }
    updateCombat()
    updateProgress()
    respawn()
    say(stage.intro, seconds: 4)
  }

  /// Returns to the given ground, or to the start of the course.
  private func respawn(at safe: (surface: Int, point: GroundPoint)? = nil) {
    if overview { toggleMap() }
    pauseInput()
    guard !complete else { return }
    tipUntil = 0
    checkpoint = safe
    let key = safe?.surface ?? 0
    position = safe?.point ?? world.spawn
    stride = Self.pace
    stepEase = 0
    floorID = key
    lastSurface = key
    stickyStart = nil
    launched = -10
    velocityY = 0
    y = world.surfaces[key].height
    velocity = .zero
    cameraHeight = y
    arenaWeight = 0
    heading = .pi
    orbit = IslandCamera()
    knockback = .zero
    slam = nil
    resetTricks()
    bufferedUntil = -10
    grace = safe == nil ? 0 : 1.3
    lastSafeTime = CACurrentMediaTime()
    landed = lastSafeTime
  }

  private func steer(_ touch: UITouch) {
    let point = touch.location(in: self)
    let delta = GroundPoint(Float(point.x - stick.center.x), Float(point.y - stick.center.y))
    let length = simd_length(delta)
    let raw = length > 9 ? delta / max(41, length) : .zero
    // Ignore tiny lateral jitter while aiming straight up or down.
    move = abs(raw.x) < 0.09 ? GroundPoint(0, raw.y) : raw
    orbit.steer(move)
    thumb.center = CGPoint(x: 60 + CGFloat(move.x) * 38, y: 60 + CGFloat(move.y) * 38)
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard !complete && !overview && !leaving && tale == nil else { return }
    for touch in touches {
      let point = touch.location(in: self)
      if movementTouch == nil && stick.frame.insetBy(dx: -25, dy: -24).contains(point) {
        movementTouch = touch
        steer(touch)
      } else if jumpTouch == nil && jump.frame.insetBy(dx: -29, dy: -29).contains(point) {
        jumpTouch = touch
        if floorID != nil || CACurrentMediaTime() - lastSafeTime < 0.12 {
          beginCharge(at: CACurrentMediaTime())
        } else if !kickWall(at: CACurrentMediaTime()) {
          beginSlam()
        }
      } else if lookTouch == nil {
        lookTouch = touch
        dragStart = point
        dragAxis = nil
      }
    }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      if touch === movementTouch { steer(touch) }
      if touch === lookTouch {
        let before = touch.previousLocation(in: self)
        let now = touch.location(in: self)
        let dx = abs(now.x - dragStart.x)
        let dy = abs(now.y - dragStart.y)
        if dragAxis == nil, max(dx, dy) > 10 {
          dragAxis = dy > dx * 1.35 ? .vertical : .horizontal
          if dragAxis == .horizontal { orbit.beginDrag() }
        }
        if dragAxis == .horizontal {
          orbit.drag(dx: Float(now.x - before.x))
        }
      }
    }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      if touch === movementTouch {
        move = .zero
        orbit.steer(.zero)
        movementTouch = nil
        thumb.center = CGPoint(x: 60, y: 60)
      }
      if touch === lookTouch {
        if dragAxis == .horizontal {
          orbit.endDrag(at: CACurrentMediaTime())
        }
        lookTouch = nil
        dragAxis = nil
      }
      if touch === jumpTouch {
        jumpTouch = nil
        let now = CACurrentMediaTime()
        guard let began = held else {
          // A tap just before touchdown becomes a short hop on landing.
          if slam == nil { bufferedUntil = now + 0.14 }
          continue
        }
        held = nil
        if floorID != nil || now - lastSafeTime < 0.12 {
          jump(charge: min(1, Float(now - began) / 0.82), pressed: began, at: now)
        }
      }
    }
  }

  private func beginCharge(at now: Double) {
    held = now
    phase = 0
    fx.play(world.surfaces[lastSurface].candy?.sound ?? 0, 0)
  }

  private func resetTricks() {
    chain = JumpChain()
    wall = WallHold()
    kickDrift = 0
    flip = nil
  }

  /// A jump from the button, which may continue a run of well timed jumps.
  private func jump(charge: Float, pressed: Double, at now: Double) {
    let count = chain.jump(pressed: pressed, released: now, landed: landed, running: orbit.speed > 0.4)
    launch(charge: max(charge, JumpChain.charge[count - 1]), at: now, boost: JumpChain.boost[count - 1])
    guard count == 3 else { return }
    flip = 0
    fx.munyu()
    ripple(at: position.at(y + 0.06))
  }

  private func kickWall(at now: Double) -> Bool {
    guard slam == nil, let normal = wall.kick(at: now) else { return false }
    // Close to the ground the button belongs to the next jump.
    let floor = world.surfaces.filter { $0.contains(position) && $0.height <= y }.map(\.height).max()
    if let floor, y - floor < 0.5 { return false }
    wall.spend()
    chain = JumpChain()
    flip = nil
    // Round walls would send every kick a little further off course, so aim
    // at the middle of a wall waiting on the other side.
    var aim = normal
    var nearest: Float = 5
    for s in world.surfaces where s.candy == nil && !s.bridge && s.height > y + 0.04 {
      let delta = s.center - position
      let distance = simd_length(delta)
      guard distance - s.radius < nearest, simd_dot(delta / max(0.001, distance), normal) > 0.6
      else { continue }
      nearest = distance - s.radius
      aim = delta / distance
    }
    velocity = aim * WallHold.push
    velocityY = WallHold.lift
    knockback = .zero
    kickDrift = WallHold.drift
    heading = atan2(aim.x, aim.y)
    launched = now
    launchDepth = 0.8
    stickyStart = nil
    lastSafeTime = -1
    bufferedUntil = -10
    let contact = position - normal * 0.25
    spray(.init(1, 0.95, 0.82), at: contact.at(y + 0.3), shards: false)
    fx.play(1, 3)
    return true
  }

  private func takeoff(charge: Float, boost: Float) -> Float {
    let pad = world.surfaces[lastSurface].candy
    var speed = 7.1 + charge * 3.5 + (pad == nil ? 0 : 2.45) + boost
    if pad == .foam { speed += 0.6 }
    if stage.id == .jelly, case .jelly = pad { speed += 2.7 * charge * charge }
    return speed
  }

  private func launch(charge: Float, at now: Double, boost: Float = 0) {
    let pad = world.surfaces[lastSurface].candy
    velocityY = takeoff(charge: charge, boost: boost)
    if stage.id == .jelly, case .jelly = pad, charge > 0.72 { ripple(at: position.at(y + 0.06)) }
    launched = now
    launchDepth = charge
    // A spin or a timed jump leaves in the frame it lands, so the pad has to
    // keep shaking without its rider.
    if pad != nil {
      aftershocks[lastSurface] = (now, max(0.55, charge, pressure[lastSurface] ?? 0))
    }
    if case .slime = pad { stickyStart = position }
    floorID = nil
    lastSafeTime = -1
    bufferedUntil = -10
    fx.play(pad?.sound ?? 0, 3)
  }

  // Near the floor, or over open water, the button only buffers the next jump.
  private func beginSlam() {
    guard slam == nil else { return }
    let floor = world.surfaces.filter { $0.contains(position) && $0.height <= y }
      .map(\.height).max()
    guard let floor, y - floor > 0.9 else { return }
    // In the middle of a triple jump, an early tap is meant for the landing.
    if chain.count > 0, orbit.speed > 0.4, velocityY < 0, y - floor < -velocityY * 0.15 { return }
    chain = JumpChain()
    slam = 0
    velocity = .zero
    knockback = .zero
    stickyStart = nil
    fx.play(1, 0)
  }

  private func finishSlam(on key: Int, at now: Double) {
    slam = nil
    let s = world.surfaces[key]
    ripple(at: position.at(y + 0.06))
    fx.munyu()
    let before = defeatedCount
    let foes: [IslandFoe] = enemies + (chief.map { [$0] } ?? [])
    for enemy in foes
    where enemy.squishy && !enemy.defeated && enemy.cooldown == 0
      && abs(enemy.base - y) < 0.9 && simd_distance(enemy.position, position) < 1.2 + enemy.reach
    {
      enemy.strike(from: position)
      spray(.init(1, 0.66, 0.8), at: enemy.position.at(enemy.base + 0.5), shards: false)
      struck(enemy)
    }
    scoreDefeats(since: before)
    // Soft ground gives the whole press back as one huge bounce.
    if s.candy != nil { launch(charge: 1, at: now, boost: 1) }
  }

  private func ripple(at p: SIMD3<Float>, size: Float = 1) {
    let wave = SCNNode(geometry: SCNTorus(ringRadius: CGFloat(size), pipeRadius: 0.07))
    wave.geometry?.firstMaterial?.lightingModel = .constant
    wave.geometry?.firstMaterial?.diffuse.contents = tint(0xffb3cf)
    wave.castsShadow = false
    wave.simdPosition = p
    world.root.addChildNode(wave)
    wave.runAction(
      .sequence([
        .customAction(duration: 0.36) { node, elapsed in
          let t = Float(elapsed) / 0.36
          node.simdScale = .init(0.4 + 1.6 * t, 1 - 0.6 * t, 0.4 + 1.6 * t)
          node.opacity = CGFloat(1 - t * t)
        }, .removeFromParentNode(),
      ]))
  }

  private var defeatedCount: Int { enemies.filter { $0.defeated }.count }

  // Every fifth enemy gives back a heart.
  private func scoreDefeats(since before: Int) {
    let count = defeatedCount
    if count / 5 > before / 5 && lives < 3 {
      lives += 1
      say("5体やっつけた！ ハートが1つ回復")
      spray(.init(1, 0.3, 0.45), at: position.at(y + 1), shards: false)
    }
    updateCombat()
    if count == enemies.count && count > before { win(.foes, "敵をぜんぶ倒してむにゅの実をゲット！") }
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { pauseInput() }
  @objc private func pauseInput() {
    move = .zero
    orbit.steer(.zero)
    dragAxis = nil
    thumb.center = CGPoint(x: 60, y: 60)
    movementTouch = nil
    jumpTouch = nil
    lookTouch = nil
    held = nil
    bufferedUntil = -10
    previousTime = 0
    fx.stop()
  }

  private func land(on key: Int, at time: Double) {
    let s = world.surfaces[key]
    floorID = key
    aftershocks[key] = nil
    y = s.height
    let impact = -velocityY / 14
    velocityY = 0
    lastSurface = key
    lastSafeTime = time
    landed = time
    wall = WallHold()
    kickDrift = 0
    flip = nil
    if let lesson = stage.lessons[key] { say(lesson, seconds: 5) }
    guard let candy = s.candy else {
      fx.land(.ground, strength: impact)
      return
    }
    if candy == .wax && broken.insert(key).inserted {
      world.replaceWax(key, cracked: true)
      spray(.init(1, 0.86, 0.57), at: s.center.at(y + 0.04), shards: true)
      fx.crack()
    } else {
      fx.land(Feedback.Landing(candy), strength: impact)
      if candy == .foam { spray(.init(0.68, 0.94, 1), at: s.center.at(y), shards: false) }
    }
    if stage.id == .chocolate || stage.id == .jelly,
      let i = world.dropSpots.firstIndex(of: key)
    {
      completeObjective(i)
    }
  }

  private func spray(_ color: SIMD3<Float>, at p: SIMD3<Float>, shards: Bool) {
    for i in 0..<16 {
      let a = Float(i) * 2.39996
      let n = SCNNode()
      if shards {
        let shape = UIBezierPath()
        shape.move(to: .zero)
        shape.addLine(to: CGPoint(x: 0.25, y: 0.09))
        shape.addLine(to: CGPoint(x: 0.035, y: 0.34))
        shape.close()
        n.geometry = SCNShape(path: shape, extrusionDepth: 0.045)
      } else {
        n.geometry = SCNSphere(radius: 0.045 + CGFloat(i % 4) * 0.023)
      }
      let m = SCNMaterial()
      m.diffuse.contents = UIColor(
        red: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: 1)
      n.geometry?.materials = [m]
      world.root.addChildNode(n)
      n.simdPosition = p
      n.runAction(
        .sequence([
          .customAction(duration: 0.78) { node, elapsed in
            let t = Float(elapsed)
            let radius = 0.25 + t * Float(i % 5 + 3) * 0.44
            let h = t * (Float(i % 4) * 0.7 + 3.0) - (shards ? 8 : 3) * t * t
            node.simdPosition = p + SIMD3(radius * cos(a), h, radius * sin(a))
            node.eulerAngles = SCNVector3(9 * t, a, t * 14)
            node.opacity = CGFloat(max(0, 1 - t * t * 1.65))
          }, .removeFromParentNode(),
        ]))
    }
  }

  private func movePlayer(_ dt: Float, _ now: Double) {
    let direction = orbit.direction
    // A quick tap between chained jumps keeps the run going.
    let rolling = held.map { chain.continues(pressed: $0, at: now, landed: landed) } ?? true
    let running = rolling && slam == nil && orbit.speed > 0.85
    let onCake = floorID.map { world.surfaces[$0].candy == nil } ?? false
    let acceleration: Float =
      kickDrift > 0 ? 0.8 : floorID == nil ? 10 : onCake ? stage.grip : 18
    kickDrift = max(0, kickDrift - dt)
    if onCake && running {
      stride = min(Self.sprint, stride + dt * 1.9)
    } else if !running || floorID != nil {
      stride = max(Self.pace, stride - dt * 9)
    }
    let downhill: Float = stage.id == .ice && onCake ? 1 + 0.34 * max(0, -direction.y) : 1
    let speed: Float = rolling && slam == nil ? stride * downhill : 0
    velocity += (direction * speed - velocity) * min(1, dt * acceleration)
    if simd_length_squared(direction) > 0.01 && kickDrift == 0 {
      let turn = atan2(direction.x, direction.y) - heading
      heading += atan2(sin(turn), cos(turn)) * min(1, dt * 16)
    }
    playTime += dt
    let carried = world.advance(playTime, carrying: floorID)
    position += .init(carried.x, carried.z)
    y += carried.y
    grace = max(0, grace - dt)
    for enemy in enemies { enemy.patrol(playTime, player: position.at(y), dt: dt) }
    chief?.patrol(playTime, player: position.at(y), dt: dt)
    if let chief, let radius = chief.takeImpact() {
      shake(from: chief, radius: radius)
      // The wave may have taken the last heart.
      if complete { return }
    }
    let summit = world.arena
    let inArena = stage.goal == .king && ready && !cleared && y >= summit.height - 0.1 && summit.contains(position, margin: 0.18)
    if inArena != fighting {
      fighting = inArena
      bossLabel.isHidden = !inArena
      if inArena {
        updateCombat()
        let advise = { [weak self] in
          guard let self else { return }
          say("赤い矢印から横へ逃げて、止まったら王冠を踏もう", seconds: 3.6)
        }
        if let duel = Story.duel(stage.id), !Story.heard(duel) {
          play(duel, then: advise)
          return
        }
        advise()
      } else {
        // The king waits where it is instead of jumping back to the middle.
        boss.calm()
      }
    }
    if fighting && boss.confront(position, dt: dt * stage.fury) && held == nil { fx.rush() }
    updateChiefLabel()
    var next = position + (velocity + knockback) * dt
    knockback *= exp(-dt * 7.5)
    // Let the soft pad cradle the player as they charge, including edge landings.
    if held != nil, let key = floorID, world.surfaces[key].candy != nil {
      next += (world.surfaces[key].center - next) * min(1, dt * 5)
    }
    let stepUp = Self.stepUp(grounded: floorID != nil, velocityY)
    next = collide(next, y, in: world.surfaces, grounded: floorID != nil, stepUp, dt) {
      touchWall($0, $1, now)
    }
    position = next
    let support = ground(at: position, y + stepUp, in: world.surfaces)
    let previousY = y
    // Walk down a step as smoothly as up.
    if let here = floorID, let key = support, key != here, world.surfaces[key].candy == nil {
      let height = world.surfaces[key].height
      if abs(height - y) <= 0.65 {
        stepEase += y - height
        y = height
        floorID = key
        lastSurface = key
        if let lesson = stage.lessons[key] { say(lesson, seconds: 5) }
      }
    }
    stepEase *= exp(-dt * 13)
    velocityY -= stage.gravity * dt
    if slam == nil && wall.slides(at: now) { velocityY = max(velocityY, -WallHold.slide) }
    if let time = slam {
      // Hang for a moment, then drop.
      slam = time + dt
      velocityY = time < 0.14 ? 0 : -20
    }
    y += velocityY * dt
    interactWithEnemies(from: previousY, now: now)
    if complete { return }
    if let key = support, velocityY <= 0, y <= world.surfaces[key].height {
      let arrived = key != floorID
      velocityY = 0
      y = world.surfaces[key].height
      lastSafeTime = now
      let s = world.surfaces[key]
      if s.candy == nil && !s.bridge && firmGround(around: position, at: s.height) {
        checkpoint = (key, position)
      }
      if arrived {
        land(on: key, at: now)
        if slam != nil { finishSlam(on: key, at: now) }
        if floorID != nil {
          // Honour a button pressed on the way down.
          if jumpTouch != nil && held == nil {
            beginCharge(at: now)
          } else if now < bufferedUntil {
            jump(charge: 0, pressed: now, at: now)
          }
        }
      }
    } else {
      floorID = nil
    }
    if y < -1.43 {
      if stage.scalding {
        lives -= 1
        fx.hurt()
        updateCombat()
        if lives == 0 {
          finish(.gameOver)
          return
        }
      }
      respawn(at: checkpoint)
      say(stage.scalding ? "あちち！ チョコの海はハートが減るよ" : "落ちた場所の近くから、もう一度！")
    }
    shadow.isHidden = support == nil
    if let key = support {
      let s = world.surfaces[key]
      shadow.simdPosition = position.at(s.height + 0.018)
      shadow.opacity = CGFloat(0.23 / max(1, 1 + (y - s.height) * 0.55))
      shadow.isHidden = s.candy != nil && floorID != nil
    }
  }

  private static func stepUp(grounded: Bool, _ velocityY: Float) -> Float {
    grounded ? 0.65 : velocityY < 0 ? 0.25 : 0.04
  }

  /// Keeps a step of the way out of trunks and cake walls. The guide foresees
  /// jumps with the same rules.
  private func collide(
    _ step: GroundPoint, _ y: Float, in surfaces: [IslandSurface], grounded: Bool, _ stepUp: Float,
    _ dt: Float, touch: (Int, GroundPoint) -> Void
  ) -> GroundPoint {
    var next = step
    for (id, solid) in world.solids.enumerated() where y < solid.top {
      let delta = next - solid.center
      let distance = simd_length(delta)
      if distance < solid.radius + 0.21 {
        let normal = delta / max(distance, 0.001)
        next = solid.center + normal * (solid.radius + 0.21)
        // Tree trunks are too thin to push off from.
        if solid.radius > 0.5 { touch(-1 - id, normal) }
      }
    }
    // Raised tiers act as walls until the jump clears their lip.
    for (id, s) in surfaces.enumerated() where s.height > y + stepUp {
      // Keep the rider's belly out of the cake while airborne.
      let belly: Float = !grounded && s.candy == nil && s.height > y + 0.65 ? 0.26 : 0
      guard !s.bridge && s.contains(next, margin: belly) else { continue }
      let delta = next - s.center
      let distance = simd_length(delta)
      let normal = delta / max(0.001, distance)
      next = s.center + normal * max(s.radius + 0.001, min(s.radius + belly, distance + 4 * dt))
      if s.candy == nil && y > s.height - world.depth(s) - 0.3 { touch(id, normal) }
    }
    return next
  }

  /// The highest floor underfoot that is not above the limit.
  private func ground(at p: GroundPoint, _ limit: Float, in surfaces: [IslandSurface]) -> Int? {
    var support: Int?
    for (id, s) in surfaces.enumerated() where s.height <= limit && s.contains(p, margin: 0.08) {
      if let prev = support, surfaces[prev].height >= s.height { continue }
      support = id
    }
    return support
  }

  /// Follows the jump that releasing the button now would make, with the stick
  /// kept where it is.
  private func forecast(pressed: Double, at now: Double) -> Flight {
    var chain = chain, wall = wall
    let count = chain.jump(pressed: pressed, released: now, landed: landed, running: orbit.speed > 0.4)
    let charge = min(1, Float(now - pressed) / 0.82)
    var rise = takeoff(
      charge: max(charge, JumpChain.charge[count - 1]), boost: JumpChain.boost[count - 1])
    var p = position, height = y, speed = velocity, pace = stride
    let direction = orbit.direction
    var flight = Flight(points: [p.at(height)])
    let dt: Float = 1 / 90
    var time: Float = 0
    while time < 5 {
      time += dt
      let surfaces = world.surfaces(at: playTime + time)
      if orbit.speed <= 0.85 { pace = max(Self.pace, pace - dt * 9) }
      speed += (direction * pace - speed) * min(1, dt * 10)
      let stepUp = Self.stepUp(grounded: false, rise)
      let clock = now + Double(time)
      p = collide(p + speed * dt, height, in: surfaces, grounded: false, stepUp, dt) { id, normal in
        if clings(to: id, normal, moving: speed, from: p, height, in: surfaces) {
          wall.touch(id, normal: normal, at: clock)
        }
      }
      let support = ground(at: p, height + stepUp, in: surfaces)
      rise -= stage.gravity * dt
      if wall.slides(at: clock) { rise = max(rise, -WallHold.slide) }
      height += rise * dt
      if let support, rise <= 0, height <= surfaces[support].height {
        flight.landing = (support, p.at(surfaces[support].height))
        flight.points.append(p.at(surfaces[support].height))
        break
      }
      if height < -1.43 { break }
      if time >= Float(flight.points.count) * Flight.interval { flight.points.append(p.at(height)) }
    }
    return flight
  }

  private func updateGuide(_ now: Double) {
    // A quick tap does not need a guide.
    guard let began = held, now - began > 0.1, floorID != nil || now - lastSafeTime < 0.12,
      tale == nil, !complete, !overview, !leaving
    else {
      flight = nil
      guide.hide()
      return
    }
    let next = forecast(pressed: began, at: now)
    flight = next
    guide.show(next, time: playTime)
  }

  /// Whether cake continues on every side, across the seams between meadows.
  private func firmGround(around p: GroundPoint, at height: Float) -> Bool {
    [GroundPoint(1, 0), .init(-1, 0), .init(0, 1), .init(0, -1)].allSatisfy { side in
      world.surfaces.contains {
        $0.candy == nil && abs($0.height - height) <= 0.65 && $0.contains(p + side)
      }
    }
  }

  private func clings(
    to id: Int, _ normal: GroundPoint, moving velocity: GroundPoint, from p: GroundPoint, _ y: Float,
    in surfaces: [IslandSurface]
  ) -> Bool {
    // Only a rider heading into the wall holds on to it.
    guard simd_dot(velocity, normal) < -1.2 else { return false }
    guard id >= 0 else { return true }
    // The low steps of a hill are not walls.
    let floor = surfaces.filter { $0.contains(p) && $0.height <= y + 0.04 }.map(\.height).max() ?? -1.28
    return surfaces[id].height - floor > 1.2
  }

  private func touchWall(_ id: Int, _ normal: GroundPoint, _ now: Double) {
    guard floorID == nil, slam == nil,
      clings(to: id, normal, moving: velocity, from: position, y, in: world.surfaces)
    else { return }
    wall.touch(id, normal: normal, at: now)
    kickDrift = 0
    if wall.slides(at: now) && velocityY < 0 {
      heading = atan2(-normal.x, -normal.y)
      if flip != nil { flip = nil }
    }
  }

  /// How deep a surface is pressed after an impact. Below zero it stretches up.
  private static func swing(_ candy: Footing?, _ age: Float) -> Float {
    switch candy {
    case .pudding: return 0.46 * exp(-age * 3.4) * cos(18 * age)
    case .jelly: return 0.56 * exp(-age * 4.3) * cos(25 * age)
    case .macaron: return 0.43 * exp(-age * 4.7)
    case .slime: return 0.50 * exp(-age * 3.7)
    default: return exp(-age * 6) * cos(age * 19) * 0.46
    }
  }

  private func animate(_ time: Double, _ dt: Float, travel: Float) {
    let age = Float(time - landed)
    let current = floorID.flatMap { world.surfaces[$0].candy }
    let pressing = held.map { Float(time - $0) } ?? 0
    let amount = min(1, pressing / 0.82)
    if held != nil {
      let next = pressing > 0.82 ? 2 : pressing > 0.09 ? 1 : 0
      if next != phase {
        phase = next
        fx.play(current?.sound ?? 0, next)
      }
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    charge.strokeEnd = CGFloat(amount)
    CATransaction.commit()
    let impulse = Self.swing(current, age)
    let press: Float = held != nil ? 0.16 + amount * 0.84 : impulse
    let onGround = floorID != nil
    let release = Float(time - launched)
    let spring = launchDepth * max(0, 1 - release / 0.075)
    let squash =
      slam != nil ? 0.75 : onGround ? press : spring - max(0, min(0.26, abs(velocityY) * 0.026)) * (1 - spring)
    var sink: Float = world.surfaces[lastSurface].candy != nil && !onGround ? 0.62 * spring : 0
    for (i, node) in world.soft {
      let s = world.surfaces[i]
      let old = pressure[i] ?? 0
      guard i == floorID || pressure[i] != nil || aftershocks[i] != nil else { continue }
      let elasticity: Float = s.candy?.sound == 1 ? 13 : 5
      var force = i == floorID ? press : old * exp(-dt * elasticity)
      if i != floorID, let shock = aftershocks[i] {
        let age = Float(time - shock.began)
        force = shock.strength * Self.swing(s.candy, age) / Self.swing(s.candy, 0)
        if age > 1.6 { aftershocks[i] = nil }
      }
      if abs(force) < 0.001 { force = 0 }
      if force == 0 && i != floorID { pressure[i] = nil } else { pressure[i] = force }
      let dist = simd_length_squared(position - s.center)
      if i == floorID { sink = force * (0.20 + 0.42 * exp(-1.55 * dist)) }
      world.library.deform(node, pressure: force, shadow: i == floorID ? 1 : 0, height: s.height)
    }
    // Use actual ground travel so pushing against a wall stays silent.
    let walking = onGround && held == nil && orbit.speed > 0 && !overview && !complete
    let speed = walking && dt > 0 ? travel / dt : 0
    let gait = min(1, speed / 4)
    if speed > 0.1 {
      // abs(sin(walk)) touches the floor at the start and every half cycle.
      let next = walk + travel * 2.2
      let contact = walk == 0 || Int(next / .pi) != Int(walk / .pi)
      walk = next.truncatingRemainder(dividingBy: 2 * .pi)
      if contact && age > 0.16 && time - lastFootstep > 0.14 {
        fx.footstep(current?.sound ?? 0, strength: gait, pan: walk < .pi ? -0.11 : 0.11)
        lastFootstep = time
      }
    } else {
      walk = 0
    }
    let step = gait * abs(sin(walk))
    hero.simdPosition = position.at(y - sink + 0.19 * step + stepEase)
    hero.simdEulerAngles = .init(
      0.075 * gait, heading + 2 * .pi * min(1, (slam ?? 0) / 0.14), gait * 0.065 * sin(walk))
    if let t = flip {
      // Two forward somersaults around the belly instead of the feet.
      let turn = min(1, t / 0.75)
      let spin =
        simd_quatf(angle: heading, axis: .init(0, 1, 0))
        * simd_quatf(angle: 4 * .pi * turn * (2 - turn), axis: .init(1, 0, 0))
      let belly = SIMD3<Float>(0, 0.8, 0)
      hero.simdOrientation = spin
      hero.simdPosition += belly - spin.act(belly)
      flip = turn < 1 ? t + dt : nil
    }
    rider.pose(compression: squash + 0.33 * gait * (1 - step), speed: velocityY, time: playTime + storyClock)
    hero.opacity = grace > 0 && sin(playTime * 21) > 0 ? 0.53 : 1
    strand.isHidden = true
    if let anchor = stickyStart, !onGround && release < 0.32 {
      let source = anchor.at(
        world.surfaces[lastSurface].height - 0.62 * (pressure[lastSurface] ?? 0))
      let offset = hero.simdPosition + SIMD3<Float>(0, 0.09, 0) - source
      let length = simd_length(offset)
      if length > 0.02 {
        let thickness = 0.18 * (1 - release / 0.32)
        strand.isHidden = false
        strand.simdPosition = source + offset / 2
        strand.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: offset / length)
        strand.simdScale = .init(thickness, length * 0.52, thickness)
      }
    } else {
      stickyStart = nil
    }
    pointer.center = mapPoint(position)
  }

  private func camera(_ dt: Float) {
    if let tale {
      frame(tale.beats[page])
      return
    }
    if overview {
      let aspect = Float(bounds.width / max(1, bounds.height))
      let distance = max(60, 68 / max(aspect, 0.48))
        * max(0.5, (world.extent + world.arena.height * 0.55) / 31)
      let target = (world.mapCenter + GroundPoint(0, world.extent * 0.07)).at(3.2)
      cameraNode.simdPosition = target + simd_normalize(SIMD3<Float>(2.6, 9.3, 7.45)) * distance
      cameraNode.simdLook(at: target)
      return
    }
    orbit.advance(
      dt, now: CACurrentMediaTime(), auto: autoTurn, dragging: dragAxis == .horizontal,
      grounded: floorID != nil && held == nil && !complete)
    pointer.transform = CGAffineTransform(rotationAngle: CGFloat(-orbit.yaw))
    // Follow the landing surface, not each hop. Only a large change in
    // elevation needs to move the camera before the rider lands.
    let level = world.surfaces[lastSurface].height
    cameraHeight += (level - cameraHeight) * (1 - exp(-dt * 6))
    cameraHeight = min(y + 1.1, max(y - 4.25, cameraHeight))
    let back = GroundPoint(sin(orbit.yaw), cos(orbit.yaw))
    // Ease the framing towards the arena as the rider crosses the centre.
    // A dash behind the rider must not take the king past the camera.
    let targetWeight: Float = fighting && !complete ? 1 : 0
    arenaWeight += (targetWeight - arenaWeight) * (1 - exp(-dt * 4.5))
    let delta = world.finish - position
    let along = simd_dot(delta, back)
    let extra = max(0, 5.2 + along)
    let offset = (delta - back * along) * 0.36 + back * extra
    let eye = (position + back * 10.2 + offset * arenaWeight).at(
      cameraHeight + 5.5 + 0.45 * arenaWeight)
    cameraNode.simdPosition = eye
    cameraNode.simdOrientation = simd_quatf(angle: orbit.yaw, axis: SIMD3(0, 1, 0))
    world.updateObstructions(from: eye, to: position.at(y + 0.95))
  }

  @objc private func tick() {
    guard hasRendered else { return }
    let now = CACurrentMediaTime()
    let elapsed = previousTime == 0 ? 1 / 60.0 : min(0.05, now - previousTime)
    previousTime = now
    let dt = Float(elapsed)
    let previousPosition = position
    if tale != nil {
      pageTime += dt
      storyPanel.follow()
      storyClock += dt
    } else if !complete && !overview && !leaving {
      // Bound each integration step even when the frame rate drops.
      let count = max(1, Int(ceil(elapsed * 90)))
      for _ in 0..<count {
        movePlayer(dt / Float(count), now)
        if complete || tale != nil { break }
      }
      if !complete && tale == nil { collect() }
    } else if outcome == .victory && floorID == nil {
      // Finish the last bounce in front of the newly unlocked windmill.
      velocityY -= stage.gravity * dt
      y += velocityY * dt
      let turn = orbit.yaw - heading
      heading += atan2(sin(turn), cos(turn)) * min(1, dt * 10)
      if y <= world.arena.height {
        floorID = stage.summit
        y = world.arena.height
        velocityY = 0
        landed = now
      }
    }
    tip.isHidden = now > tipUntil || tale != nil
    tintWorld(dt)
    updateRevival()
    updateGuide(now)
    animate(now, dt, travel: simd_distance(previousPosition, position))
    camera(dt)
  }
}

// MARK: Telling the story

extension IslandView {
  private func play(_ tale: Tale, then: @escaping () -> Void) {
    if overview { toggleMap() }
    pauseInput()
    self.tale = tale
    afterTale = then
    velocity = .zero
    // The tales of the castle are staged around the spot where the rider arrives.
    if stage.id == .hub { respawn(at: nil) }
    for control in hud { control.isHidden = true }
    bossLabel.isHidden = true
    insertSubview(storyPanel, belowSubview: cover)
    if stage.goal == .king { boss.node.isHidden = false }
    if stage.goal == .berry { world.goalBerry.isHidden = false }
    updateProjection()
    open(0)
  }

  private func open(_ number: Int) {
    guard let tale else { return }
    page = number
    pageTime = 0
    let beat = tale.beats[number]
    if hasRendered { readPage() }
    // Wherever the two stand, neither blocks the other's close-up.
    var throne = false, portrait = false
    if case .throne = beat.shot { throne = true }
    if case .hero = beat.shot { portrait = true }
    // Use a fresh pose when replaying the encounter after a defeat.
    portraitChief?.node.removeFromParentNode()
    portraitChief = nil
    if case .chief = beat.shot, let spec = stage.chief {
      let visitor = spec.spawn(on: world.surfaces[spec.surface])
      cast.addChildNode(visitor.node)
      portraitChief = visitor
    }
    chief?.node.isHidden = portraitChief != nil
    hero.isHidden = throne || portraitChief != nil
    if stage.goal == .king { boss.node.isHidden = portrait }
    if case .duo = beat.shot, actor == nil {
      // The king stands next to the rider, both facing the castle.
      actor = IronGuard(
        center: position + .init(2.3, -0.1), path: .zero, height: y, phase: 0, king: true)
      actor?.node.simdEulerAngles.y = .pi
      if let actor { cast.addChildNode(actor.node) }
    }
    act(beat.cue)
  }

  private func readPage() {
    guard let tale else { return }
    let beat = tale.beats[page]
    let prepared = nextLine ?? Feedback.prepareSpeech(beat, muted: fx.quiet)
    storyPanel.isHidden = false
    storyPanel.show(beat, prepared: prepared, feedback: fx)
    nextLine = page + 1 < tale.beats.count
      ? Feedback.prepareSpeech(tale.beats[page + 1], muted: fx.quiet) : nil
  }

  private func turnPage() {
    // A tap meant for the game must not turn the first page unread.
    guard let tale, pageTime > 0.45 else { return }
    // The first tap during a line shows the rest of it.
    guard storyPanel.finished else {
      fx.endSpeech()
      storyPanel.finish()
      return
    }
    if page + 1 < tale.beats.count {
      fx.play(0, 1)
      open(page + 1)
    } else {
      endTale()
    }
  }

  private func endTale() {
    guard let told = tale else { return }
    Story.finish(told)
    nextLine?.cancel()
    nextLine = nil
    storyPanel.stopReading()
    fx.endSpeech()
    tale = nil
    actor = nil
    portraitChief = nil
    chief?.node.isHidden = false
    cast.childNodes.forEach { $0.removeFromParentNode() }
    storyPanel.isHidden = true
    for control in hud { control.isHidden = false }
    enemyLabel.isHidden = !stage.isCourse
    bossLabel.isHidden = !fighting
    hero.isHidden = false
    rider.reset()
    updateProgress()
    updateProjection()
    previousTime = 0
    let then = afterTale
    afterTale = nil
    then?()
  }

  /// Tells the tales of this place again, from the menu.
  private func retell() {
    guard !complete, !leaving, tale == nil else { return }
    var tales = [Tale]()
    if stage.id == .hub {
      tales = [Story.opening] + [Story.ending, Story.homecoming].filter { Story.heard($0) }
    } else if let arrival = Story.arrival(stage.id) {
      tales = [arrival]
    }
    func tell(_ rest: ArraySlice<Tale>) {
      guard let first = rest.first else { return greet() }
      play(first) { tell(rest.dropFirst()) }
    }
    tell(tales[...])
  }

  private func act(_ cue: Beat.Cue) {
    let throne = GroundPoint(0, -8.6)
    switch cue {
    case .none: break
    case .kingLands:
      if stage.id == .hub {
        let king = IronGuard(
          center: throne, path: .zero, height: world.surfaces[1].height, phase: 0, king: true)
        let rest = king.node.simdPosition
        king.node.simdPosition.y += 9
        let fall = SCNAction.move(to: SCNVector3(rest.x, rest.y, rest.z), duration: 0.42)
        fall.timingMode = .easeIn
        king.node.runAction(
          .sequence([fall, .run { [weak self] _ in DispatchQueue.main.async { self?.fx.clang() } }]))
        cast.addChildNode(king.node)
        actor = king
      } else {
        fx.clang()
      }
    case .theft:
      // The berries leave the castle for the five paintings.
      for i in 0..<BerryBook.limit {
        let goal = stage.paintings[i % stage.paintings.count].center.at(1.4)
        let a = Float(i) * 2.39996
        let from = SIMD3<Float>(1.6 * sin(a), 8.4 + 0.12 * Float(i % 5), -15 + 1.6 * cos(a))
        let berry = world.berryModel()
        berry.simdScale = .init(repeating: 0.62)
        berry.simdPosition = from
        cast.addChildNode(berry)
        berry.runAction(
          .sequence([
            .wait(duration: 0.4 + Double(i) * 0.09),
            .customAction(duration: 1.1) { node, elapsed in
              let t = Float(elapsed) / 1.1
              node.simdPosition = from + (goal - from) * t + SIMD3(0, 3.4 * sin(t * .pi), 0)
              node.simdEulerAngles.y = t * 9
            }, .scale(to: 0, duration: 0.15), .removeFromParentNode(),
          ]))
      }
      fx.play(1, 3)
    case .hop:
      hop()
    case .squeeze:
      hop()
      fx.stomp()
      actor?.node.runAction(
        .sequence([
          .wait(duration: 0.25),
          .customAction(duration: 1.5) { node, elapsed in
            let t = Float(elapsed)
            let wobble = 0.34 * exp(-t * 2.1) * cos(t * 13)
            node.simdScale = .init(1 + wobble * 0.5, 1 - wobble, 1 + wobble * 0.5)
          },
        ]))
    case .homecoming:
      for i in 0..<BerryBook.limit {
        let berry = world.berryModel()
        berry.simdScale = .init(repeating: 0.62)
        cast.addChildNode(berry)
        let phase = Float(i) * 2 * .pi / Float(BerryBook.limit)
        berry.runAction(
          .repeatForever(
            .customAction(duration: 8) { node, elapsed in
              let a = phase + Float(elapsed) * .pi / 4
              let swing = 0.35 * sin(2 * a)
              node.simdPosition = .init(3.2 * sin(a), 7.6 + swing, -16.9 + 3.2 * cos(a))
              node.simdEulerAngles.y = a
            }))
      }
      fx.play(1, 3)
    }
  }

  private func hop() {
    fx.play(1, 3)
    rider.node.runAction(
      .repeat(
        .customAction(duration: 0.5) { node, elapsed in
          let t = Float(elapsed) / 0.5
          node.simdPosition.y = 3.2 * t * (1 - t)
        }, count: 2))
  }

  private func frame(_ beat: Beat) {
    var eye: SIMD3<Float>, target: SIMD3<Float>
    var push: Float = 0.12
    let me = position.at(y)
    switch beat.shot {
    case .castle: (eye, target) = (.init(1.5, 6.2, 8), .init(0, 4.2, -15))
    case .spire: (eye, target) = (.init(3.4, 8.8, -6.2), .init(0, 7.9, -16.9))
    case .throne:
      let king = actor?.node.parent != nil && stage.id == .hub ? GroundPoint(0, -8.6) : boss.position
      let floor = stage.id == .hub ? world.surfaces[1].height : world.arena.height
      (eye, target) = (king.at(floor) + .init(1.7, 2.1, 5.4), king.at(floor) + .init(0, 0.75, 0))
    case .garden: (eye, target) = (.init(0, 7.6, 13.5), .init(0, 2.6, -8))
    case .hero:
      let side = GroundPoint(-cos(heading), sin(heading)) * 1.1
      let front = GroundPoint(sin(heading), cos(heading)) * 5
      (eye, target) = ((side + front).at(1.8) + me, me + .init(0, 1.1, 0))
    case .duo: (eye, target) = (me + .init(0.9, 2.1, -6.8), me + .init(1.15, 1, 0))
    case .painting(let id):
      let frame = stage.paintings.first { $0.stage == id }
      let spot = (frame?.center ?? .zero).at(0)
      let a = frame?.angle ?? 0
      (eye, target) = (spot + .init(7.8 * sin(a), 2.9, 7.8 * cos(a)), spot + .init(0, 2.2, 0))
    case .finish:
      let place = world.finish.at(world.arena.height)
      (eye, target) = (place + .init(4.5, 5, 13), place + .init(0, 1.5, -1))
      push = 0.22
    case .chief:
      guard let visitor = portraitChief else { return }
      let focus = visitor.position.at((visitor.top + visitor.base) / 2)
      (eye, target) = (focus + .init(1.85, 2.1, 6.6), focus)
      visitor.node.simdEulerAngles.y = 0.22 + 0.15 * sin(pageTime * 2)
    case .target:
      let s = world.surfaces[world.dropSpots.first ?? 0]
      let place = s.center.at(s.height)
      (eye, target) = (place + .init(2.6, 3, 8), place + .init(0, 0.6, 0))
    }
    let subject = target + .init(0, 0.8, 0)
    // Leave the lower part of the picture to the caption.
    target.y -= simd_distance(eye, target) * 0.16
    let t = min(1, pageTime / 5)
    eye += (target - eye) * push * t * (2 - t)
    cameraNode.simdPosition = eye
    // Name the up direction, or the horizon tips a little further every frame.
    cameraNode.simdLook(at: target, up: .init(0, 1, 0), localFront: .init(0, 0, -1))
    world.updateObstructions(from: eye, to: subject)
  }

  private func tintWorld(_ dt: Float) {
    guard stage.id == .hub, let camera = cameraNode.camera else { return }
    let goal = tale?.beats[page].colour ?? Story.colour()
    colour += (goal - colour) * CGFloat(1 - exp(-dt * 2.4))
    camera.saturation = colour
  }
}

extension IslandView {
  /// Mochi and chiefs leave a heart behind, and the chief its berry.
  private func struck(_ enemy: IslandFoe) {
    guard let foe = enemy as? SweetFoe else { return }
    if foe === chief, let spec = stage.chief {
      if foe.defeated {
        dropChiefBerry(from: foe, at: foe.position)
        say(
          world.chiefBerry.parent == nil
            ? "\(spec.name)をやっつけた！" : "\(spec.name)をやっつけた！ むにゅの実を落としたよ",
          seconds: 3.5)
      } else {
        say("\(spec.name)にきいてる！ あと\(foe.health)回")
      }
      updateCombat()
    }
    guard foe.defeated, foe.chief || foe.kind == .mochi else { return }
    let heart = world.dropHeart(at: foe.position.at(foe.floor + 0.6))
    heartDrops.append((heart, foe.position, foe.floor))
  }

  private func dropChiefBerry(from foe: SweetFoe, at spot: GroundPoint) {
    guard !holds(.chief), world.chiefBerry.parent == nil else { return }
    world.dropBerry(world.chiefBerry, at: spot.at(foe.floor + 1.25))
  }

  private func collectHearts() {
    guard lives < 3 else { return }
    guard
      let i = heartDrops.firstIndex(where: {
        simd_distance(position, $0.spot) < 1.15 && y > $0.floor - 0.4 && y < $0.floor + 2.3
      })
    else { return }
    let drop = heartDrops.remove(at: i)
    drop.node.removeAllActions()
    drop.node.runAction(.sequence([.scale(to: 0, duration: 0.18), .removeFromParentNode()]))
    lives += 1
    updateCombat()
    fx.play(1, 3)
    spray(.init(1, 0.3, 0.45), at: position.at(y + 1), shards: false)
    hearts.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
    UIView.animate(withDuration: 0.32) { self.hearts.transform = .identity }
    say("ハートが1つ回復！")
  }

  private func updateChiefLabel() {
    guard !fighting, !complete else { return }
    guard let chief, let spec = stage.chief, !chief.defeated,
      simd_distance(position, chief.position) < 10, abs(y - chief.floor) < 3.5
    else {
      if !bossLabel.isHidden { bossLabel.isHidden = true }
      return
    }
    if bossLabel.isHidden && CACurrentMediaTime() > tipUntil {
      say(chief.hint, seconds: 3.5)
    }
    bossLabel.text =
      "\(spec.name)   " + String(repeating: "◆", count: chief.health)
      + String(repeating: "◇", count: chief.fullHealth - chief.health)
    bossLabel.accessibilityLabel = "\(spec.name) 残り\(chief.health)"
    bossLabel.isHidden = false
  }

  /// Leaves the result screen and lets the rider walk to the warp hole.
  private func walkOn() {
    guard outcome == .victory else { return }
    outcome = nil
    cleared = true
    warpArmed = false
    fighting = false
    result.isHidden = true
    hearts.alpha = 1
    for control in hud { control.isHidden = false }
    bossLabel.isHidden = true
    updateProgress()
    updateCombat()
    say("ゴールの金色のうずに飛び込むと、お城へ帰れるよ", seconds: 4)
  }

  private func enterWarp() {
    guard cleared, world.warp.parent != nil else { return }
    let distance = simd_distance(position, world.finish)
    if distance > 1.9 { warpArmed = true }
    if warpArmed && distance < 1.05 && y < world.arena.height + 1.2 { warpHome() }
  }

  /// The picture wavers and melts into the castle's sky.
  private func warpHome() {
    guard !leaving else { return }
    if UIAccessibility.isReduceMotionEnabled {
      bankBerries()
      travel(to: .hub)
      fx.play(1, 3)
      return
    }
    bankBerries()
    leaving = true
    pauseInput()
    let shot = snapshot()
    for control in hud { control.isHidden = true }
    bossLabel.isHidden = true
    result.isHidden = true
    let ripple = WarpRipple(frame: bounds, image: shot, glow: tint(Stage.hub.theme.haze))
    insertSubview(ripple, belowSubview: cover)
    fx.play(1, 3)
    ripple.run { [weak self] in self?.enter?(.hub) }
  }

  private func interactWithEnemies(from oldY: Float, now: Double) {
    if fighting && contact(boss, from: oldY, now: now) { return }
    if let chief, contact(chief, from: oldY, now: now) { return }
    for enemy in enemies {
      if contact(enemy, from: oldY, now: now) { return }
    }
  }

  private func contact(_ enemy: IslandFoe, from oldY: Float, now: Double) -> Bool {
    guard !enemy.defeated && enemy.cooldown == 0 else { return false }
    let offset = position - enemy.position
    let distance = simd_length(offset)
    guard distance < enemy.reach && y > enemy.base - 0.25 else { return false }
    // Resolve the downward crossing first, even if a short hop ends in the
    // same physics step. A side contact cannot count as a stomp.
    if velocityY < 0 && floorID == nil && oldY >= enemy.top - enemy.forgiveness
      && y <= enemy.top + 0.015 && (slam != nil || !enemy.spiky)
    {
      let before = defeatedCount
      let lid = enemy.top
      enemy.strike(from: position)
      struck(enemy)
      scoreDefeats(since: before)
      slam = nil
      y = lid
      velocityY = enemy.bounce
      launched = now
      launchDepth = 0.85
      lastSafeTime = -1
      stickyStart = nil
      knockback = .zero
      held = nil
      resetTricks()
      let metal = enemy is IronGuard
      spray(
        metal ? .init(1, 0.76, 0.29) : .init(1, 0.66, 0.8), at: enemy.position.at(lid - 0.14),
        shards: metal)
      if enemy.king {
        if enemy.defeated { finish(.victory) } else { say("王冠にひびが入った！ あと\(enemy.health)回") }
      }
      if metal { fx.clang() } else { fx.stomp() }
      return true
    }
    guard grace <= 0, distance < enemy.reach - 0.045, y < enemy.top - 0.075 else { return false }
    hurt(by: enemy, offset: offset)
    return true
  }

  /// A crab's landing sends a wave along its ledge. Only a rider in the air is safe.
  private func shake(from foe: SweetFoe, radius: Float) {
    let offset = position - foe.position
    // Out of sight, out of hearing.
    guard simd_length(offset) < 16 else { return }
    ripple(at: foe.position.at(foe.floor + 0.05), size: radius / 2)
    fx.stomp()
    guard grace <= 0, !complete, floorID != nil, abs(y - foe.floor) < 0.35,
      simd_length(offset) < radius
    else { return }
    hurt(by: foe, offset: offset)
  }

  private func hurt(by enemy: IslandFoe, offset: GroundPoint) {
    // A second hit in the same frame must not take a heart the rider no longer has.
    guard !complete, lives > 0 else { return }
    let distance = simd_length(offset)
    lives -= 1
    updateCombat()
    if lives == 0 { finish(.gameOver) }
    fx.hurt()
    if complete { return }
    hearts.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
    UIView.animate(withDuration: 0.32) { self.hearts.transform = .identity }
    let away = distance > 0.001 ? offset / distance : GroundPoint(0, 1)
    knockback = away * 8.5
    velocity = .zero
    velocityY = 3.65
    grace = 1.65
    floorID = nil
    held = nil
    slam = nil
    resetTricks()
    lastSafeTime = -1
    say(enemy.hint, seconds: 2)
  }
}

/// Counts jumps that follow each other closely: hop, higher hop, somersault.
struct JumpChain {
  static let charge: [Float] = [0, 0.7, 1]
  static let boost: [Float] = [0, 0.6, 2.4]
  /// How long after a landing the next press still counts, and how long it may last.
  static let window = 0.25, tap = 0.3
  private(set) var count = 0

  func continues(pressed: Double, at now: Double, landed: Double) -> Bool {
    count > 0 && pressed - landed < Self.window && now - pressed < Self.tap
  }

  /// Returns which jump of the chain this is, from 1 to 3. Every well timed jump
  /// after the second is another somersault, for as long as the timing holds.
  mutating func jump(pressed: Double, released: Double, landed: Double, running: Bool) -> Int {
    let timed = running && continues(pressed: pressed, at: released, landed: landed)
    count = timed ? min(count + 1, 3) : 1
    return count
  }
}

/// Remembers the wall the rider leans on. The same wall works only once until
/// another wall or the ground is touched, so a single cliff cannot be climbed.
struct WallHold {
  static let push: Float = 6.2, lift: Float = 10.2, drift: Float = 0.24, slide: Float = 2.6
  static let memory = 0.16
  private var id: Int?, spent: Int?
  private var normal = GroundPoint.zero
  private var time = -10.0

  mutating func touch(_ id: Int, normal: GroundPoint, at now: Double) {
    if id != spent { spent = nil }
    (self.id, self.normal, time) = (id, normal, now)
  }
  func slides(at now: Double) -> Bool { id != nil && id != spent && now - time < 0.05 }
  func kick(at now: Double) -> GroundPoint? {
    id != nil && id != spent && now - time < Self.memory ? normal : nil
  }
  mutating func spend() {
    spent = id
    time = -10
  }
}

// Angles describe the camera's position behind the rider, measured from +Z.
// A stationary thumb defines a world-space course, even during a 180° turn.
private struct IslandCamera {
  private(set) var yaw: Float = 0
  private var dragYaw: Float = 0
  private var manualUntil: Double = 0
  private var returning = false
  private var recentTurn: Float = 1
  private var stickAngle: Float?
  private var inputYaw: Float = 0
  private(set) var course: Float = 0
  private(set) var speed: Float = 0

  private func wrapped(_ a: Float) -> Float { atan2(sin(a), cos(a)) }

  mutating func steer(_ input: GroundPoint) {
    speed = simd_length(input)
    guard speed > 0 else {
      stickAngle = nil
      return
    }
    let offset = atan2(-input.x, -input.y)
    if let previous = stickAngle {
      let change = wrapped(offset - previous)
      // Radial movement controls speed. Thumb jitter must not continually
      // rebase the travel direction on the camera's own rotation.
      guard abs(change) > 0.075 || (offset == 0 && previous != 0) else { return }
      if abs(change) > 1.85 || abs(offset) < 0.06 {
        inputYaw = yaw
      } else if abs(offset) < abs(previous) {
        // Moving back towards "up" first absorbs the angle already
        // covered by the camera. The remaining motion steers the rider.
        let travel = wrapped(yaw - inputYaw)
        let correction = min(max(-change, min(0, travel)), max(0, travel))
        inputYaw = wrapped(inputYaw + correction)
      }
    } else {
      inputYaw = yaw
    }
    stickAngle = offset
    course = wrapped(inputYaw + offset)
  }

  var direction: GroundPoint { -GroundPoint(sin(course), cos(course)) * speed }

  mutating func beginDrag() {
    returning = false
    dragYaw = yaw
  }

  mutating func drag(dx: Float) {
    dragYaw = wrapped(dragYaw - dx * 0.006)
  }

  mutating func endDrag(at now: Double) {
    manualUntil = now + 1.25
  }

  mutating func recenter() {
    manualUntil = 0
    returning = true
  }

  mutating func advance(_ dt: Float, now: Double, auto: Bool, dragging: Bool, grounded: Bool) {
    let manual = !returning && (dragging || now < manualUntil || !auto)
    if !manual && !grounded && !returning { return }
    let target = manual ? dragYaw : course
    var error = wrapped(target - yaw)
    // Avoid flipping between left and right when the stick is near straight back.
    if abs(error) > .pi - 0.12 {
      if error * recentTurn < 0 { error += recentTurn * 2 * .pi }
    } else if abs(error) > 0.06 {
      recentTurn = error > 0 ? 1 : -1
    }
    let rate: Float = manual ? 14 : (returning ? 11 : 5.8)
    let limit: Float = dt * (manual || returning ? 6.2 : 3.25)
    let alpha = 1 - exp(-rate * dt)
    let step = min(limit, max(-limit, error * alpha))
    yaw = wrapped(yaw + step)
    if manual, speed > 0 {
      // Only an intentional orbit can turn a held course.
      course = wrapped(course + step)
      inputYaw = wrapped(inputYaw + step)
    }
    if returning && abs(error) < 0.01 {
      returning = false
      dragYaw = yaw
    }
  }
}

/// Slices a still of the course into strips and sways them like a heat haze,
/// faster and wider, until the picture dissolves into light.
final class WarpRipple: UIView {
  private var strips = [CALayer]()
  private let glow = UIView()
  private var link: CADisplayLink?
  private var start = 0.0
  private let duration = 1.45
  private var done: (() -> Void)?

  init(frame: CGRect, image: UIImage, glow colour: UIColor) {
    super.init(frame: frame)
    backgroundColor = colour
    clipsToBounds = true
    let count = 64
    let height = frame.height / CGFloat(count)
    for i in 0..<count {
      let strip = CALayer()
      strip.contents = image.cgImage
      strip.contentsGravity = .resize
      strip.contentsRect = CGRect(
        x: 0, y: CGFloat(i) / CGFloat(count), width: 1, height: 1 / CGFloat(count))
      strip.frame = CGRect(x: 0, y: CGFloat(i) * height, width: frame.width, height: height + 0.5)
      layer.addSublayer(strip)
      strips.append(strip)
    }
    glow.frame = bounds
    glow.backgroundColor = colour
    glow.alpha = 0
    addSubview(glow)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  func run(then: @escaping () -> Void) {
    done = then
    start = CACurrentMediaTime()
    let timer = CADisplayLink(target: self, selector: #selector(step))
    timer.add(to: .main, forMode: .common)
    link = timer
  }

  @objc private func step() {
    let t = min(1, (CACurrentMediaTime() - start) / duration)
    let swell = CGFloat(sin(min(1, t * 1.4) * .pi / 2))
    let amplitude = bounds.width * 0.08 * swell
    let waves = 3 + 5 * CGFloat(t)
    let time = CGFloat(t) * 26
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (i, strip) in strips.enumerated() {
      let v = CGFloat(i) / CGFloat(strips.count)
      let dx = amplitude * sin(v * waves * 2 * .pi + time)
      // Stretch a little, so the swaying strips never show their ends.
      var transform = CATransform3DMakeTranslation(dx, 0, 0)
      transform = CATransform3DScale(transform, 1 + 0.2 * swell, 1, 1)
      strip.transform = transform
    }
    CATransaction.commit()
    glow.alpha = CGFloat(max(0, (t - 0.5) / 0.5))
    guard t >= 1 else { return }
    link?.invalidate()
    link = nil
    let finished = done
    done = nil
    finished?()
  }
}
