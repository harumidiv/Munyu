import SceneKit

/// Colours of a course, so each one reads as a different place at a glance.
struct Theme {
  var sea = 0x58cde2, foam = 0xa6f4fa
  var sky = 0x9adfff, haze = 0xc4efff
  var cloud = 0xffffff, hills = [0x6ecbb7, 0x86d6bf]
  var cakes = [0xe3a65d, 0xeab779, 0xd78959, 0xe89880]
  var icing = [0xb6df7a, 0xffb764, 0x68dcb9, 0xffb9d3, 0xff90ad, 0x7fe0e3]
  var sun = 0xfff5e1, shade = 0xe5e2ff
  var brightness: CGFloat = 1
  enum Weather { case clear, snow, embers, stars }
  var weather = Weather.clear

  /// The fog would swallow stars made of geometry, so they are part of the sky.
  var backdrop: Any {
    guard weather == .stars else { return tint(sky) }
    let size = CGSize(width: 2048, height: 1024)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      let colors = [tint(0x15143f).cgColor, tint(sky).cgColor, tint(haze).cgColor] as CFArray
      let fade = CGGradient(colorsSpace: nil, colors: colors, locations: [0, 0.3, 0.5])
      if let fade {
        context.cgContext.drawLinearGradient(
          fade, start: .zero, end: CGPoint(x: 0, y: size.height), options: .drawsAfterEndLocation)
      }
      for i in 0..<520 {
        let x = CGFloat(i) * 0.618034 * size.width
        let y = 20 + pow(CGFloat(i) / 520, 0.8) * 480
        let r = 0.9 + 1.5 * abs(sin(CGFloat(i) * 7.3))
        tint([0xffffff, 0xfff0b0, 0xc9d8ff][i % 3]).setFill()
        UIBezierPath(
          ovalIn: CGRect(
            x: x.truncatingRemainder(dividingBy: size.width), y: y, width: 2 * r, height: 2 * r)
        ).fill()
      }
    }
  }
}

/// A soft platform that slides back and forth around its resting place.
struct Mover {
  let sway: SIMD3<Float>
  var period: Float = 5
  var phase: Float = 0
  var orbit = SIMD3<Float>.zero
  func offset(_ time: Float) -> SIMD3<Float> {
    let angle = time * 2 * .pi / period + phase
    return sway * sin(angle) + orbit * cos(angle)
  }
}

struct Painting {
  let center: GroundPoint
  let stage: Stage.ID
  /// Which way the painting faces, measured from +Z.
  let angle: Float
}

struct Tree {
  let x: Float, z: Float, surface: Int, color: Int
  init(_ x: Float, _ z: Float, on surface: Int, _ color: Int) {
    (self.x, self.z, self.surface, self.color) = (x, z, surface, color)
  }
}

struct Stage {
  enum ID: String, CaseIterable { case hub, island, jelly, ice, chocolate, night }
  enum Goal { case none, berry, king }

  let id: ID
  let name: String
  let intro: String
  /// Berries needed before the painting lets the rider in.
  var price = 0
  var theme = Theme()
  let spawn: GroundPoint
  let surfaces: [IslandSurface]
  var movers = [Int: Mover]()
  var drops = [Int]()
  var foes = [FoeSpot]()
  var trees = [Tree]()
  var paintings = [Painting]()
  var goal = Goal.none
  /// The finish holds the last berry or the king, even at the bottom of the ski run.
  var summit = 0
  /// The surface that holds the hidden berry.
  var secret: Int?
  /// Biscuit trails laid on the ground, which lead the way across wide land.
  var paths = [[GroundPoint]]()
  var gravity: Float = 22
  /// Shown on landing on a surface.
  var lessons = [Int: String]()
  /// Towers that can only be climbed by kicking from one to the other.
  var towers = [Int]()
  /// How quickly the rider's speed follows the stick on cake.
  var grip: Float = 18
  /// Falling costs a heart instead of only a walk back.
  var scalding = false
  /// Cake reaches down to the sea, unless the islands float.
  var floating = false
  var fury: Float = 1
  /// The strong one that guards a berry of its own.
  var chief: Chief?

  var objective: String {
    switch id {
    case .hub, .island: return "しずく"
    case .jelly: return "着地"
    case .ice: return "ゲート"
    case .chocolate: return "封印"
    case .night: return "月のしずく"
    }
  }

  var enemyGuide: String {
    switch id {
    case .hub: return "王冠の中ボスは金ぶちの紫の点。倒すとむにゅの実を落とすよ"
    case .island: return "ふたば豆は1回、もちは2回踏もう。花畑のハチは赤い印の場所に急降下！"
    case .jelly: return "ソーダうおは下りてきたら踏もう。2つ目の輪の右にいるカニの波はジャンプ！"
    case .ice: return "ペンギンは折り返しを狙おう。最初のカーブ右の雪原にセイウチがいるよ"
    case .chocolate: return "火のこプリンと火口の手前のチョコ竜は、炎が消えたら踏もう。プレスも効くよ！"
    case .night: return "流れ星の子と真ん中の星にいるフクロウは、低く飛ぶときに踏もう！"
    }
  }

  var allDrops: Int { (1 << drops.count) - 1 }
  var isCourse: Bool { goal != .none }
  static var courses: [Stage] { ID.allCases.map(Stage.named).filter(\.isCourse) }

  static func named(_ id: ID) -> Stage {
    switch id {
    case .hub: return hub
    case .island: return island
    case .jelly: return jelly
    case .ice: return ice
    case .chocolate: return chocolate
    case .night: return night
    }
  }
}

/// A big resident that takes several stomps and drops a berry when beaten.
struct Chief {
  let name: String
  let kind: SweetFoe.Kind
  let surface: Int
  let center: GroundPoint
  let roam: Float

  func spawn(on floor: IslandSurface) -> SweetFoe {
    SweetFoe(kind, home: center, roam: roam, height: floor.height, phase: 0.6)
  }
}

/// Four berries in every course. They outlive a game over and a replay.
enum BerryBook {
  // Keep the original save key and bit positions so previously earned rewards carry over.
  enum Berry: Int, CaseIterable { case goal = 0, foes = 1, secret = 2, chief = 3 }
  private static func key(_ id: Stage.ID) -> String { "stars.\(id.rawValue)" }

  static func mask(_ id: Stage.ID, in store: UserDefaults = SaveFile.current.store) -> Int {
    store.integer(forKey: key(id)) & 0b1111
  }
  static func has(_ berry: Berry, _ id: Stage.ID, in store: UserDefaults = SaveFile.current.store) -> Bool {
    mask(id, in: store) & (1 << berry.rawValue) != 0
  }
  static func total(in store: UserDefaults = SaveFile.current.store) -> Int {
    Stage.ID.allCases.reduce(0) { $0 + mask($1, in: store).nonzeroBitCount }
  }
  static var limit: Int { Stage.courses.count * Berry.allCases.count }

  /// Returns true the first time a berry is won.
  @discardableResult
  static func award(_ berry: Berry, _ id: Stage.ID, in store: UserDefaults = SaveFile.current.store) -> Bool {
    guard !has(berry, id, in: store) else { return false }
    store.set(mask(id, in: store) | 1 << berry.rawValue, forKey: key(id))
    return true
  }
  static func row(_ id: Stage.ID, in store: UserDefaults = SaveFile.current.store) -> String {
    Berry.allCases.map { has($0, id, in: store) ? "🍓" : "○" }.joined()
  }

  /// Where to open the game. A run from before the castle existed continues on
  /// the island, and a windmill already won there counts as its first berry.
  static func opening(in store: UserDefaults = SaveFile.current.store) -> Stage.ID {
    if let saved = store.string(forKey: "stage").flatMap(Stage.ID.init) { return saved }
    if store.object(forKey: "islandKing") as? Int == 0 { award(.goal, .island, in: store) }
    else if store.integer(forKey: "islandDew") != 0 || store.integer(forKey: "islandGuards") != 0 {
      return .island
    }
    return .hub
  }
}

// MARK: The castle garden

extension Stage {
  static let hub = Stage(
    id: .hub, name: "むにゅ城の広場", intro: "額縁に飛び込んで、コースへ出発しよう！",
    spawn: .init(0, 8.6),
    surfaces: [
      .init(center: .init(0, 1.5), radius: 9.6, height: 0),
      .init(center: .init(0, -13), radius: 7.6, height: 0.55),
      .init(center: .init(-3.1, 3.4), radius: 1.3, height: 0.56, candy: .jelly(0x3cc5ff)),
      .init(center: .init(3.1, 3.4), radius: 1.3, height: 0.56, candy: .macaron(0xff83a6)),
      // A practice ground for wall kicks.
      .init(center: .init(-13.4, -7.6), radius: 4.2, height: 0.35),
      .init(center: .init(-15.85, -8.4), radius: 1.45, height: 5.6),
      .init(center: .init(-10.95, -8.4), radius: 1.45, height: 5.6),
    ],
    trees: [
      .init(-8, -0.5, on: 0, 0x64ba62), .init(8, -0.5, on: 0, 0x64ba62),
      .init(-5.9, -11.2, on: 1, 0xff909c), .init(5.9, -11.2, on: 1, 0xff909c),
    ],
    paintings: [
      .init(center: .init(-7.3, 3.2), stage: .island, angle: 1.35),
      .init(center: .init(-5.3, -3), stage: .jelly, angle: 0.72),
      .init(center: .init(5.3, -3), stage: .ice, angle: -0.72),
      .init(center: .init(7.3, 3.2), stage: .chocolate, angle: -1.35),
      .init(center: .init(0, -12.6), stage: .night, angle: 0),
    ],
    lessons: [
      4: "壁キックの練習場！ 2本の塔の間で、壁に触れたらもう一度ジャンプ",
      5: "壁キック成功！ コースの崖でも使えるよ", 6: "壁キック成功！ コースの崖でも使えるよ",
    ],
    towers: [5, 6])
}

/// Lays out wide land. Steps of up to 0.6 can simply be walked, so stacked
/// layers make hills and rows of small ones make winding roads.
private struct Land {
  private(set) var surfaces = [IslandSurface]()
  private(set) var trees = [Tree]()
  private(set) var foes = [FoeSpot]()
  static let step: Float = 0.55

  @discardableResult
  mutating func cake(_ x: Float, _ z: Float, _ radius: Float, _ height: Float, plain: Bool = false)
    -> Int
  {
    surfaces.append(.init(center: .init(x, z), radius: radius, height: height, plain: plain))
    return surfaces.count - 1
  }

  @discardableResult
  mutating func pad(_ x: Float, _ z: Float, _ height: Float, _ candy: Footing, _ radius: Float = 1.3)
    -> Int
  {
    surfaces.append(.init(center: .init(x, z), radius: radius, height: height, candy: candy))
    return surfaces.count - 1
  }

  mutating func bridge(_ x: Float, _ z: Float, _ height: Float) {
    surfaces.append(.init(center: .init(x, z), radius: 2.05, height: height, bridge: true))
  }

  /// Layers that can be walked up from any side. Returns the top one.
  @discardableResult
  mutating func hill(_ x: Float, _ z: Float, _ radii: [Float], on base: Float) -> Int {
    for (i, radius) in radii.enumerated() {
      cake(x, z, radius, base + Float(i + 1) * Self.step, plain: i < radii.count - 1)
    }
    return surfaces.count - 1
  }

  /// A road up the side of a round cliff. Angles are in degrees from +Z.
  mutating func road(
    around cliff: Int, from start: Float, to end: Float, rising base: Float, width: Float = 2.4
  ) {
    let c = surfaces[cliff]
    let count = Int(ceil((c.height - base) / Self.step)) - 1
    for i in 0..<count {
      let a = (start + (end - start) * Float(i) / Float(max(1, count - 1))) * .pi / 180
      let p = c.center + GroundPoint(sin(a), cos(a)) * (c.radius + width * 0.25)
      let height = base + (c.height - base) * Float(i + 1) / Float(count + 1)
      cake(p.x, p.y, width, height, plain: true)
    }
  }

  /// Evenly spaced stepping stones from the rim of one cake to another.
  @discardableResult
  mutating func stones(_ a: Int, _ b: Int, _ candies: [Footing]) -> [Int] {
    let from = surfaces[a], to = surfaces[b]
    let line = to.center - from.center
    let length = simd_length(line), dir = line / length
    let space = length - from.radius - to.radius
    return candies.enumerated().map { i, candy in
      let t = Float(i + 1) / Float(candies.count + 1)
      let p = from.center + dir * (from.radius + space * t)
      return pad(p.x, p.y, from.height + (to.height - from.height) * t + 0.3, candy)
    }
  }

  private func top(_ p: GroundPoint) -> Int {
    surfaces.indices.filter { surfaces[$0].contains(p) && surfaces[$0].candy == nil }
      .max { surfaces[$0].height < surfaces[$1].height } ?? 0
  }

  mutating func tree(_ color: Int, _ spots: [(Float, Float)]) {
    for (x, z) in spots { trees.append(.init(x, z, on: top(.init(x, z)), color)) }
  }

  mutating func foe(_ kind: SweetFoe.Kind, _ x: Float, _ z: Float, _ roam: Float) {
    let p = GroundPoint(x, z)
    foes.append(.init(surface: top(p), center: p, kind: .sweet(kind, roam: roam)))
  }
  mutating func iron(_ x: Float, _ z: Float, _ path: GroundPoint) {
    let p = GroundPoint(x, z)
    foes.append(.init(surface: top(p), center: p, kind: .iron(path)))
  }
  func chief(_ name: String, _ kind: SweetFoe.Kind, on surface: Int, roam: Float) -> Chief {
    Chief(name: name, kind: kind, surface: surface, center: surfaces[surface].center, roam: roam)
  }
  mutating func ghost(over stone: Int) {
    foes.append(
      .init(surface: stone, center: surfaces[stone].center, kind: .sweet(.ghost, roam: 1.8)))
  }
}

// MARK: Course 1, the windmill island

extension Stage {
  static let island: Stage = {
    var land = Land()
    // Three meadows joined into one field, and the foot of the mountain.
    let meadow = land.cake(0, 0, 26, 0)
    let west = land.cake(-30, -8, 15, 0.5)
    let east = land.cake(31, -4, 14, 0.45)
    let foot = land.cake(0, -40, 22, 0.55)
    // The mountain: a road winds up three cliffs to the windmill.
    let low = land.cake(0, -44, 15, 3.6)
    let high = land.cake(0, -45, 10.5, 7.2)
    let summit = land.cake(0, -46, 7.15, 10.8)
    land.road(around: low, from: 12, to: 40, rising: 0.55)
    land.road(around: high, from: 70, to: 125, rising: 3.6)
    land.road(around: summit, from: 200, to: 275, rising: 7.2, width: 2)
    // Soft shortcuts for those who would rather bounce.
    land.pad(-5.9, -27.6, 1.1, .pudding, 1.25)
    land.pad(-8.4, -35, 4.2, .jelly(0x3cc5ff), 1.2)
    land.pad(4.5, -38.2, 7.8, .foam, 1.1)
    // Around the field.
    let first = land.pad(0, 9, 0.58, .macaron(0xff83a6), 1.5)
    land.hill(13, 5, [6.5, 4.6, 2.8], on: 0)
    land.cake(-13, 8, 4, 1.9)
    land.pad(-8, 9.5, 0.56, .jelly(0xff9960))
    let windy = land.hill(-34, -12, [8.4, 6, 3.6], on: 0.5)
    land.cake(37, 1, 3.6, 2.3)
    land.pad(33, 3.4, 1, .slime(0x61e6a2))
    let cove = land.cake(-53.5, -8, 4.8, 0.5)
    land.bridge(-46.85, -8, 0.52)
    // A tower of cake off the mountain, an orchard, and an island far out.
    let tower = land.cake(-30, -41, 7, 5)
    let gap = land.stones(low, tower, [.foam, .jelly(0x3cc5ff)])
    let orchard = land.cake(28, -34, 9, 2.2)
    land.stones(east, orchard, [.pudding])
    let prize = land.pad(29, -35, 2.8, .macaron(0xac85ee), 1.4)
    let far = land.cake(56, -22, 5.5, 2.6)
    let strait = land.stones(east, far, [.jelly(0x3cc5ff), .wax])
    let step = land.pad(6, -65.2, 1.6, .foam)
    let secret = land.pad(9.7, -68.7, 3.6, .macaron(0xffd24f), 1.5)

    // A low flower bed on the central path. The rider can step up from either side.
    let garden = land.cake(0, -10.6, 5.6, 0.48)
    let chief = land.chief("みつばち女王", .honeyBee, on: garden, roam: 3.2)

    // The order is the bit order of the saved progress. Only append to it.
    land.foe(.sprout, 0, 15.5, 2.4)
    land.foe(.sprout, -24.5, -0.5, 2.4)
    land.foe(.konpeito, 24, 1.5, 1.2)
    land.iron(-25, -14, .init(0.6, 2.4))
    land.foe(.sprout, 29, -9, 2.4)
    land.iron(-13, 8, .init(1.7, 0))
    land.foe(.konpeito, -29.5, -41, 1.8)
    land.iron(37, 1, .init(0, 1.5))
    land.foe(.mochi, -53.8, -8, 2)
    land.foe(.konpeito, 25, -31, 1)
    land.iron(4, -31.5, .init(1.8, 0))
    land.foe(.sprout, -6, 1, 2.8)
    land.foe(.sprout, 9, -10, 1.4)
    land.foe(.mochi, 57, -22.6, 2)
    land.ghost(over: strait[0])
    land.ghost(over: gap[0])
    land.ghost(over: gap[1])
    land.ghost(over: step)
    land.foe(.sprout, 8.5, 17, 2)
    land.foe(.sprout, -14, -17, 2.8)
    land.foe(.konpeito, 10, -25, 1.2)
    land.iron(-33, 1.5, .init(2.4, 0))
    land.foe(.sprout, 32, -30, 1.4)
    land.foe(.mochi, -12, -42, 1)

    land.tree(0x64ba62, [(6, 22), (-6, 22), (15, 15), (-17, 15), (-7, -15), (19, -12), (-20, 9)])
    land.tree(0xff909c, [(-39, 0), (-24, -19), (-41, -17), (-36, 4), (-4.86, -50.25), (4.86, -50.25)])
    land.tree(0xffb248, [(38, -10), (27, 6), (42, -2), (24, -14)])
    land.tree(0xba94ef, [(33, -38), (22.5, -37), (28, -27.5), (34.5, -32), (25, -40)])
    land.tree(0x83d9f1, [(-33, -45.5), (-34.5, -38.5), (-55.5, -11), (59, -19.5), (53, -19.5)])
    land.tree(0x66c9a4, [(-15, -30), (17, -33), (-17.5, -50), (-9.5, -53), (11.8, -52.2), (1.5, -22)])
    _ = (meadow, west, foot, cove)
    var course = Stage(
      id: .island, name: "しずくの島", intro: "カチコチ王が風車を止めた！ 金のしずくを5つ集めよう",
      spawn: .init(0, 21.5), surfaces: land.surfaces, drops: [first, windy, prize, far, tower],
      foes: land.foes, trees: land.trees, goal: .king, summit: summit, secret: secret,
      paths: [
        [.init(0, 19), .init(0, 12)], [.init(0, 5), .init(0, -8), .init(2, -24)],
        [.init(-4, -4), .init(-19, -4.5), .init(-27, -7)], [.init(5, -4), .init(18, -3), .init(27, -4)],
        [.init(31, -11), .init(30, -17)], [.init(40, -8), .init(43, -10.5)],
        [.init(-38, -7), .init(-44, -8)],
      ])
    course.chief = chief
    return course
  }()
}

// MARK: Course 2, a zigzag climb between two waterfalls

extension Stage {
  static let jelly: Stage = {
    var land = Land()
    let start = land.cake(0, 25, 9, 0)
    let pools = [
      land.cake(-11, 9, 6, 3), land.cake(3, -3, 6, 6), land.cake(16, -18, 6, 9),
      land.cake(0, -31, 6, 12), land.cake(-17, -42, 6, 15),
    ]
    let finish = land.cake(-6, -59, 8, 18)
    let blue = Footing.jelly(0x30dbfa), pink = Footing.jelly(0xff79bc)
    let route = [start] + pools + [finish]
    var movers = [Int: Mover]()
    var targets = [Int]()
    for (i, edge) in zip(route, route.dropFirst()).enumerated() {
      let from = land.surfaces[edge.0], to = land.surfaces[edge.1]
      let direction = simd_normalize(to.center - from.center)
      let stones = land.stones(edge.0, edge.1, i == 0 ? [blue] : [blue, pink])
      if i > 0 {
        movers[stones[1]] = .init(
          sway: .init(-direction.y, 0.48, direction.x), period: 4.6, phase: Float(i))
        targets.append(land.pad(from.center.x, from.center.y, from.height + 0.55, pink))
      }
    }

    // A side stream leads to the secret, then rejoins the main climb.
    let lagoon = land.cake(-21, -11, 7.4, 6)
    let bank = land.cake(-18, -27, 5, 9)
    land.stones(pools[0], lagoon, [.foam, blue])
    land.stones(lagoon, bank, [pink])
    land.stones(bank, pools[3], [blue, .foam])
    land.pad(-31.7, -11, 7.3, .foam)
    let secret = land.pad(-36, -13, 9.2, .macaron(0xffd24f), 1.5)
    // The crab pool shares a walkable rim with the second landing.
    let ledge = land.cake(13.9, -3, 6.3, 6.5)
    let chief = land.chief("ラムネガニ大将", .sodaCrab, on: ledge, roam: 2.2)
    land.foe(.sodaFish, 3, 25, 2.1)
    land.foe(.sodaFish, -8, 10, 1.1)
    land.foe(.sodaFish, 5.6, -1.5, 0.8)
    land.foe(.sodaFish, 19, -17, 1.2)
    land.foe(.konpeito, 2, -34, 1.1)
    land.foe(.sodaFish, -20, -40, 1.3)
    land.foe(.sodaFish, -22, -12, 2.1)
    land.iron(-18, -27, .init(1.8, 0))
    land.iron(-6, -56, .init(3.4, 0))
    land.tree(0x77eefa, [(-6, 26), (-15, 11), (1, 1), (20, -20), (-4, -33), (-21, -44)])
    land.tree(0xff99d6, [(6, 29), (-25, -15), (-11, -62), (-1, -62)])
    var course = Stage(
      id: .jelly, name: "ぷるぷる滝のぼり", intro: "ピンクの輪に着地！ ゼリーで長押しすると大ジャンプ",
      price: 1,
      theme: Theme(
        sea: 0x4084c6, foam: 0x96f2ff, sky: 0xffc9e3, haze: 0xffe2ee, hills: [0xc9a2ee, 0xf3a6cf],
        cakes: [0x4da0d7, 0x967de3], icing: [0x8cefe8, 0xb9a5ff, 0x7fd4ff], sun: 0xfff0e6),
      spawn: .init(0, 30), surfaces: land.surfaces, movers: movers, drops: targets,
      foes: land.foes, trees: land.trees, goal: .berry, summit: finish, secret: secret,
      paths: [[.init(0, 28), .init(-4, 19)]],
      lessons: [lagoon: "滝の裏に寄り道。白い泡の先に何か光ってる！"])
    course.chief = chief
    return course
  }()
}

// MARK: Course 3, an S-shaped downhill slalom

extension Stage {
  static let ice: Stage = {
    var land = Land()
    var gates = [Int]()
    var line = [GroundPoint]()
    for i in 0...26 {
      let x = 11 * sin(Float(i) * .pi / 8)
      let z = 40 - Float(i) * 4.6
      let gate = i % 5 == 3
      let radius: Float = i == 0 || i == 26 ? 6.9 : gate ? 4.45 : 4.25
      let key = land.cake(x, z, radius, Float(26 - i) * 0.5, plain: !gate)
      line.append(.init(x, z))
      if gate { gates.append(key) }
      if i % 5 == 1 && i > 1 && i < 26 {
        land.foe(.penguin, x, z - 0.7, 1.75)
      }
    }
    let finish = line.count - 1
    // A snow shelf beside the outside of the second turn.
    let shelf = land.cake(-22, -15.2, 5.2, 7.5)
    land.pad(-29.8, -15.2, 8.8, .foam)
    let secret = land.pad(-34, -17.2, 10.4, .macaron(0xffd24f), 1.5)
    // Slide straight onto the snowfield from the first bend, or continue downhill.
    let field = land.cake(19.2, 21.6, 6.1, 11.12)
    let chief = land.chief("氷山セイウチ", .walrus, on: field, roam: 3.2)
    land.foe(.mochi, -22, -15, 2)
    land.foe(.penguin, -12.6, -79.6, 0.8)
    land.foe(.penguin, 0, 37.6, 2.1)
    land.tree(0x9defff, [(-4, 42), (4, 42), (-23, -19), (-7, -83), (-11.9, -83)])
    var course = Stage(
      id: .ice, name: "しゃりしゃり氷の大回転", intro: "山頂から一気に滑ろう！ 旗の間を5か所通過しよう",
      price: 2,
      theme: Theme(
        sea: 0x8fc4ee, foam: 0xeefaff, sky: 0x92cafa, haze: 0xe6eeff, hills: [0xd8e8fb, 0xb9d3f4],
        cakes: [0x709ace, 0x88bfe1], icing: [0xdffaff, 0xafdeff, 0xc1efff],
        sun: 0xf4f6ff, shade: 0xd8e4ff, weather: .snow),
      spawn: .init(0, 43), surfaces: land.surfaces, drops: gates,
      foes: land.foes, trees: land.trees, goal: .berry, summit: finish, secret: secret,
      paths: [line], lessons: [shelf: "コースの外に隠しルート！ 泡に乗ってみよう"], grip: 4.6)
    course.chief = chief
    return course
  }()
}


// MARK: Course 4, hot chocolate

extension Stage {
  static let chocolate: Stage = {
    var land = Land()
    land.cake(0, 22, 13, 0.4)
    let foot = land.cake(0, -14, 18, 0.9)
    let cone = land.cake(0, -16, 11.5, 4.5)
    let collar = land.cake(0, -17, 8, 8)
    let summit = land.cake(0, -17.5, 4.8, 11)
    land.road(around: cone, from: 20, to: 62, rising: 0.9)
    land.road(around: collar, from: 110, to: 180, rising: 4.5, width: 2)
    land.road(around: summit, from: 240, to: 340, rising: 8, width: 1.8)
    let west = land.cake(-34, -6, 10, 3)
    let east = land.cake(34, -6, 10, 3)
    let northWest = land.cake(-29, -38, 10, 5.6)
    let northEast = land.cake(29, -38, 10, 5.4)
    let north = land.cake(0, -55, 9.5, 7.2)
    let a = land.stones(0, foot, [.pudding])
    land.stones(foot, west, [.wax, .pudding])
    land.stones(foot, east, [.wax, .macaron(0xff9d5c)])
    let b = land.stones(west, northWest, [.pudding, .foam, .pudding])
    let c = land.stones(east, northEast, [.macaron(0xff9d5c), .foam, .macaron(0xff9d5c)])
    let d = land.stones(northWest, north, [.slime(0xffb347), .foam, .slime(0xffb347)])
    let e = land.stones(northEast, north, [.slime(0xffb347), .foam, .slime(0xffb347)])
    land.stones(north, foot, [.foam, .pudding, .foam])
    // Crags to climb on the outer islands.
    land.hill(-5.5, 20, [4, 2.4], on: 0.4)
    let westTop = land.cake(-36, -7, 4.2, 5.2)
    let eastTop = land.hill(36, -7, [5.4, 3.8, 2.4], on: 3)
    let westPeak = land.hill(-31, -40, [5.4, 3.8, 2.4], on: 5.6)
    let eastPeak = land.cake(31, -40, 4.2, 7.6)
    let northTop = land.hill(0, -57, [5, 3.2], on: 7.2)
    let step = land.pad(41.6, -41.5, 7, .foam)
    let secret = land.pad(45.7, -38.5, 8.8, .macaron(0xffd24f), 1.5)

    let seals = [westTop, eastTop, westPeak, eastPeak, northTop].map { key in
      let top = land.surfaces[key]
      return land.pad(top.center.x, top.center.y, top.height + 0.56, .wax)
    }

    // A cooled shelf between the first pudding and the volcanic cone.
    let shelf = land.cake(0, -0.65, 5.3, 1.42)
    let chief = land.chief("とろ火のチョコ竜", .lavaDrake, on: shelf, roam: 1.95)
    land.foe(.emberPudding, 1, 17, 1.9)
    land.foe(.emberPudding, -10, -4, 1.4)
    land.foe(.emberPudding, -29, -2, 2)
    land.foe(.emberPudding, 29, -3, 1)
    land.iron(-25, -34, .init(1.6, 1.2))
    land.foe(.mochi, 24, -35, 1.8)
    land.foe(.emberPudding, 5.8, -52, 0.8)
    land.ghost(over: d[1])
    land.ghost(over: e[1])
    land.foe(.emberPudding, 5.5, 25, 2)
    land.foe(.emberPudding, 14.5, -15, 1.4)
    land.foe(.emberPudding, -14.6, -17, 1)
    land.ghost(over: b[1])
    land.ghost(over: c[1])
    land.foe(.mochi, -5.8, -51.8, 1)

    land.tree(0xffb248, [(-9, 28), (-42, -2), (40, 0), (-36, -33), (35, -32), (14, -4)])
    land.tree(0xff849d, [(9, 29), (-34, 1), (28, -11), (-23, -43), (23, -44), (-14, -6)])
    land.tree(0xffd08a, [(10.5, 17), (-30, -13), (6, -60.5), (-6, -60.5), (12, -24.5)])
    var course = Stage(
      id: .chocolate, name: "とろとろチョコ火山", intro: "5つの封印を踏み割ろう！ チョコの海に落ちるとダメージ",
      price: 4,
      theme: Theme(
        sea: 0x6b2f1c, foam: 0xd9793b, sky: 0xffb27a, haze: 0xffc99a, cloud: 0xffe0c2,
        hills: [0x8a4a35, 0xa35a3c], cakes: [0x7a4630, 0x8d5336, 0x6a3b2b],
        icing: [0xd98b4f, 0xf2b066, 0xb9653f, 0xffc98c], sun: 0xffdcb0, shade: 0xffd9cf,
        weather: .embers),
      spawn: .init(0, 31), surfaces: land.surfaces,
      movers: [
        a[0]: .init(sway: .init(1.4, 0, 0), period: 4.6), b[1]: .init(sway: .init(0, 0.8, 0), period: 4.8),
        c[1]: .init(sway: .init(1.5, 0, 0), period: 4.8), d[1]: .init(sway: .init(0, 0.8, 0), period: 4.4),
        e[1]: .init(sway: .init(0, 0.8, 0), period: 4.4),
      ],
      drops: seals,
      foes: land.foes, trees: land.trees, goal: .berry, summit: summit, secret: secret,
      paths: [
        [.init(0, 28), .init(0, 10.5)], [.init(0, 2), .init(4, -2)],
        [.init(-12, -11), .init(-16, -10)], [.init(13, -10.5), .init(16, -10)],
      ], scalding: true)
    course.chief = chief
    return course
  }()
}

// MARK: Course 5, a planet with five orbiting routes

extension Stage {
  static let night: Stage = {
    var land = Land()
    land.cake(0, 27, 7, 2)
    let planet = land.cake(0, 0, 11, 5)
    // All five routes meet around the owl's orbit.
    let chief = land.chief("三日月フクロウ", .moonOwl, on: planet, roam: 3)
    let blue = Footing.jelly(0x8fb4ff), plum = Footing.jelly(0xd58bff)
    var moons = [0], movers = [Int: Mover]()
    for i in 1...4 {
      let a = Float(i) * 2 * .pi / 5
      let x = 27 * sin(a), z = 27 * cos(a)
      let moon = land.cake(x, z, 7, abs(i * 2 - 5) == 1 ? 8 : 5)
      moons.append(moon)
      land.foe(.comet, x + 3, z + 2, 1.4)
      land.tree(0xffd488, [(x - 4.9, z + 2)])
    }
    for (i, moon) in moons.enumerated() {
      let stones = land.stones(planet, moon, [plum, .foam])
      let a = Float(i) * 2 * .pi / 5
      movers[stones[0]] = .init(
        sway: .init(1.25 * cos(a), 0, -1.25 * sin(a)), period: 6, phase: a,
        orbit: .init(0.55 * sin(a), 0.38, 0.55 * cos(a)))
    }
    let court = land.cake(0, -42, 9, 11)
    for moon in [moons[2], moons[3]] {
      let crossing = land.stones(moon, court, [blue, .foam])
      land.ghost(over: crossing[1])
    }
    // A longer leap connects the outside of the two eastern moons.
    let shortcut = land.cake(26, -9, 4, 7)
    land.stones(moons[1], shortcut, [.foam])
    land.stones(shortcut, moons[2], [plum])
    land.pad(33, -9, 9, blue)
    let secret = land.pad(39, -9, 11.5, .macaron(0xffd24f), 1.5)
    land.foe(.comet, 0, 7.4, 2.4)
    land.foe(.mochi, -7.5, -2, 1.4)
    land.foe(.comet, 7.5, -2, 1.4)
    land.tree(0x8fe0ff, [(-4.8, 26), (4.8, 26), (0, -7)])
    var course = Stage(
      id: .night, name: "星めぐりの天空城", intro: "ふわっと飛んで、月のしずくを5つ集めよう",
      price: 7,
      theme: Theme(
        sea: 0x211c50, foam: 0xffea94, sky: 0x2c2a66, haze: 0x5b51a3, cloud: 0x8f86d6,
        hills: [0x564ca0, 0x6a5cb8], cakes: [0x5a4db1, 0x7865bd, 0x564b9e],
        icing: [0x9fb4ff, 0xe3a8ff, 0x8fe0ff, 0xffb0dc], sun: 0xdfe3ff, shade: 0xb9b4ff,
        brightness: 0.86, weather: .stars),
      spawn: .init(0, 31.5), surfaces: land.surfaces, movers: movers, drops: moons,
      foes: land.foes, trees: land.trees, goal: .king, summit: court, secret: secret,
      gravity: 15, lessons: [planet: "紫の足場は小さく周回するよ。左右の月の奥に天空城があるよ"],
      floating: true, fury: 1.2)
    course.chief = chief
    return course
  }()
}

// Draw the course itself inside the portal, including locked courses. Reuse the
// gameplay coordinates so moving a route never leaves the artwork out of date.
extension Stage {
  func drawCourse(in context: CGContext, diameter: CGFloat) {
    let half = diameter * 0.5
    var low = spawn, high = spawn
    for s in surfaces {
      low = simd_min(low, s.center - s.radius)
      high = simd_max(high, s.center + s.radius)
    }
    let center = (high + low) / 2
    let extent = surfaces.map { simd_distance(center, $0.center) + $0.radius }.max() ?? 1
    let scale = 0.89 * half / CGFloat(extent)
    func disk(_ point: GroundPoint, _ r: CGFloat, _ color: Int, down: CGFloat = 0) {
      let p = point - center
      let x = half + CGFloat(p.x) * scale
      let y = half + CGFloat(p.y) * scale + down
      context.setFillColor(tint(color).cgColor)
      context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    context.saveGState()
    let bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    context.addEllipse(in: bounds)
    context.clip()
    let colors = [tint(theme.sea).cgColor, tint(theme.hills[0]).cgColor] as CFArray
    if let gradient = CGGradient(colorsSpace: nil, colors: colors, locations: [0, 1]) {
      context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: half, y: diameter),
                                 options: .drawsAfterEndLocation)
    }
    let sorted = surfaces.indices.sorted { surfaces[$0].height < surfaces[$1].height }
    for i in sorted {
      let s = surfaces[i]
      let radius = max(half * 0.024, scale * CGFloat(s.radius))
      let shade = theme.cakes[i % theme.cakes.count]
      disk(s.center, radius, shade, down: half * 0.034)
      disk(s.center, radius, 0xfff4e2)
      disk(s.center, radius * 0.92, s.candy == nil ? theme.icing[i % theme.icing.count] : 0xff8fc6)
    }
    for key in drops {
      disk(surfaces[key].center, half * 0.063, 0x893c42)
      disk(surfaces[key].center, half * 0.047, 0xffd02f)
    }
    if let chief {
      disk(chief.center, half * 0.073, 0xffd24f)
      disk(chief.center, half * 0.052, 0x982be2)
    }
    disk(spawn, half * 0.06, 0xffffff)
    disk(spawn, half * 0.043, 0x264596)
    disk(surfaces[summit].center, half * 0.081, 0xffffff)
    disk(surfaces[summit].center, half * 0.061, 0xff3869)
    context.restoreGState()
  }
}
