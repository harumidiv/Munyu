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
  func offset(_ time: Float) -> SIMD3<Float> { sway * sin(time * 2 * .pi / period + phase) }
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
  enum Goal { case none, star, king }

  let id: ID
  let name: String
  let intro: String
  /// Stars needed before the painting lets the rider in.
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
  /// The surface that holds the last star, or the king.
  var summit = 0
  /// The surface that holds the hidden star.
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

/// Three stars in every course. They outlive a game over and a replay.
enum StarBook {
  enum Star: Int, CaseIterable { case goal, foes, secret }
  private static func key(_ id: Stage.ID) -> String { "stars.\(id.rawValue)" }

  static func mask(_ id: Stage.ID, in store: UserDefaults = .standard) -> Int {
    store.integer(forKey: key(id)) & 0b111
  }
  static func has(_ star: Star, _ id: Stage.ID, in store: UserDefaults = .standard) -> Bool {
    mask(id, in: store) & (1 << star.rawValue) != 0
  }
  static func total(in store: UserDefaults = .standard) -> Int {
    Stage.ID.allCases.reduce(0) { $0 + mask($1, in: store).nonzeroBitCount }
  }
  static var limit: Int { Stage.courses.count * Star.allCases.count }

  /// Returns true the first time a star is won.
  @discardableResult
  static func award(_ star: Star, _ id: Stage.ID, in store: UserDefaults = .standard) -> Bool {
    guard !has(star, id, in: store) else { return false }
    store.set(mask(id, in: store) | 1 << star.rawValue, forKey: key(id))
    return true
  }
  static func row(_ id: Stage.ID, in store: UserDefaults = .standard) -> String {
    Star.allCases.map { has($0, id, in: store) ? "★" : "☆" }.joined()
  }

  /// Where to open the game. A run from before the castle existed continues on
  /// the island, and a windmill already won there counts as its first star.
  static func opening(in store: UserDefaults = .standard) -> Stage.ID {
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

    // The order is the bit order of the saved progress. Only append to it.
    land.iron(0, 15.5, .init(2.6, 0))
    land.foe(.mochi, -24.5, -0.5, 2.4)
    land.foe(.konpeito, 24, 1.5, 1.2)
    land.iron(-25, -14, .init(0.6, 2.4))
    land.foe(.mochi, 29, -9, 2.4)
    land.iron(-13, 8, .init(1.7, 0))
    land.foe(.konpeito, -29.5, -41, 1.8)
    land.iron(37, 1, .init(0, 1.5))
    land.foe(.mochi, -53.8, -8, 2)
    land.foe(.konpeito, 25, -31, 1)
    land.iron(4, -31.5, .init(1.8, 0))
    land.foe(.mochi, -6, 1, 2.8)
    land.foe(.konpeito, 8, -10, 1.4)
    land.foe(.mochi, 57, -22.6, 2)
    land.ghost(over: strait[0])
    land.ghost(over: gap[0])
    land.ghost(over: gap[1])
    land.ghost(over: step)
    land.foe(.mochi, 8.5, 17, 2)
    land.foe(.mochi, -14, -17, 2.8)
    land.foe(.konpeito, 10, -25, 1.2)
    land.iron(-33, 1.5, .init(2.4, 0))
    land.foe(.mochi, 32, -30, 1.4)
    land.foe(.mochi, -12, -42, 1)

    land.tree(0x64ba62, [(6, 22), (-6, 22), (15, 15), (-17, 15), (-4, -14), (19, -12), (-20, 9)])
    land.tree(0xff909c, [(-39, 0), (-24, -19), (-41, -17), (-36, 4), (-4.86, -50.25), (4.86, -50.25)])
    land.tree(0xffb248, [(38, -10), (27, 6), (42, -2), (24, -14)])
    land.tree(0xba94ef, [(33, -38), (22.5, -37), (28, -27.5), (34.5, -32), (25, -40)])
    land.tree(0x83d9f1, [(-33, -45.5), (-34.5, -38.5), (-55.5, -11), (59, -19.5), (53, -19.5)])
    land.tree(0x66c9a4, [(-15, -30), (17, -33), (-17.5, -50), (-9.5, -53), (11.8, -52.2), (1.5, -22)])
    _ = (meadow, west, foot, cove)
    return Stage(
      id: .island, name: "しずくの島", intro: "カチコチ王が風車を止めた！ 金のしずくを5つ集めよう",
      spawn: .init(0, 21.5), surfaces: land.surfaces, drops: [first, windy, prize, far, tower],
      foes: land.foes, trees: land.trees, goal: .king, summit: summit, secret: secret,
      paths: [
        [.init(0, 19), .init(0, 12)], [.init(0, 5), .init(0, -8), .init(2, -24)],
        [.init(-4, -4), .init(-19, -4.5), .init(-27, -7)], [.init(5, -4), .init(18, -3), .init(27, -4)],
        [.init(31, -11), .init(30, -17)], [.init(40, -8), .init(43, -10.5)],
        [.init(-38, -7), .init(-44, -8)],
      ])
  }()
}

// MARK: Course 2, everything moves

extension Stage {
  static let jelly: Stage = {
    var land = Land()
    land.cake(0, 20, 16, 0)
    let west = land.cake(-32, 8, 13, 1)
    let east = land.cake(32, 6, 13, 1.2)
    let middle = land.cake(0, -16, 12, 2.2)
    let northWest = land.cake(-34, -27, 12, 4.6)
    let northEast = land.cake(34, -29, 12, 4.2)
    let north = land.cake(0, -48, 14, 6)
    // Every gap in the valley has something that moves.
    let a = land.stones(0, west, [.jelly(0x3cc5ff)])
    let b = land.stones(0, east, [.jelly(0xd27bff)])
    let c = land.stones(0, middle, [.jelly(0x3cc5ff), .jelly(0xff9960)])
    let d = land.stones(west, northWest, [.jelly(0xff9960), .foam])
    let e = land.stones(east, northEast, [.jelly(0xd27bff), .foam])
    let f = land.stones(northWest, north, [.pudding, .jelly(0x3cc5ff), .pudding])
    let g = land.stones(northEast, north, [.slime(0x61e6a2), .jelly(0x3cc5ff), .slime(0x61e6a2)])
    // Something to climb on every side.
    land.hill(-7, 17, [4.8, 3], on: 0)
    land.cake(8, 22, 3.4, 2)
    land.pad(4.4, 24.4, 0.6, .pudding)
    let westTop = land.hill(-34, 6, [7, 5, 3], on: 1)
    let eastTop = land.cake(35, 4, 4.4, 3.3)
    land.pad(30.2, 7, 1.8, .jelly(0xd27bff))
    let middleTop = land.hill(0, -18, [6, 4.2, 2.6], on: 2.2)
    let westPeak = land.cake(-37, -30, 4.6, 7.2)
    land.pad(-32, -26.2, 5.2, .pudding)
    let eastPeak = land.hill(36, -31, [6.5, 4.6, 2.8], on: 4.2)
    let summit = land.hill(0, -50, [9, 7.2, 5.4], on: 6)
    let step = land.pad(-48.6, -29, 6.2, .foam)
    let secret = land.pad(-52.8, -26.1, 8.2, .macaron(0xffd24f), 1.5)

    land.foe(.mochi, 3, 15, 2.6)
    land.foe(.mochi, -26, 12, 2.4)
    land.foe(.konpeito, 26, 2, 1.2)
    land.foe(.mochi, 7, -12, 2)
    land.foe(.konpeito, -29, -33, 1.2)
    land.foe(.mochi, 28, -25, 2.2)
    land.ghost(over: g[1])
    land.iron(0, -38, .init(3, 0))
    land.foe(.konpeito, -7, 28, 1.3)
    land.foe(.mochi, 38, 12, 2)
    land.foe(.konpeito, -8, -21, 0.8)
    land.ghost(over: f[1])
    land.foe(.mochi, -11, -53, 0.9)
    land.foe(.mochi, 10.5, -53, 1.2)
    land.ghost(over: step)

    land.tree(0xba94ef, [(11, 29), (-12, 25), (-40, 14), (40, -3), (42, -24), (-9, -42.5)])
    land.tree(0x83d9f1, [(-4, 33), (12, 12), (-24, 3), (24, 11), (29, -37), (9, -42.5)])
    land.tree(0xff909c, [(-38, -1), (-8, -10), (9, -20), (-27, -21), (-41, -22), (12, -47)])
    land.tree(0xffaec1, [(6, 8), (-13, 14), (-30, 17), (33, 16), (-34, -37), (-12, -47)])
    return Stage(
      id: .jelly, name: "ぷるぷるゼリー渓谷", intro: "動くゼリーに飛び乗って、谷のてっぺんを目指そう！",
      price: 1,
      theme: Theme(
        sea: 0xb79bf2, foam: 0xe6d6ff, sky: 0xffc9e3, haze: 0xffe2ee, hills: [0xc9a2ee, 0xf3a6cf],
        cakes: [0xd78fb0, 0xc58bd0, 0xe8a5b7], icing: [0x8fe3d0, 0xb9a5ff, 0x7fd4ff, 0xffa9cf],
        sun: 0xfff0e6),
      spawn: .init(0, 31), surfaces: land.surfaces,
      movers: [
        a[0]: .init(sway: .init(0, 0.8, 0), period: 5), b[0]: .init(sway: .init(0, 0, 2), period: 5),
        c[0]: .init(sway: .init(2.2, 0, 0), period: 5.5),
        c[1]: .init(sway: .init(-2.2, 0, 0), period: 5.5),
        d[0]: .init(sway: .init(0, 0.9, 0), period: 5), e[0]: .init(sway: .init(1.8, 0, 0), period: 4.6),
        f[1]: .init(sway: .init(0, 1, 0), period: 4.6), g[1]: .init(sway: .init(1, 0, 1.6), period: 5),
      ],
      drops: [westTop, eastTop, middleTop, westPeak, eastPeak],
      foes: land.foes, trees: land.trees, goal: .star, summit: summit, secret: secret,
      paths: [
        [.init(0, 28), .init(0, 7)], [.init(-3, 21), .init(-14, 14.5)], [.init(3, 18.5), .init(14, 14)],
        [.init(-28, 1), .init(-32, -3)], [.init(28, -1), .init(32, -5)],
        [.init(-26, -32), .init(-24, -33)], [.init(26, -33), .init(24, -34.5)],
      ])
  }()
}

// MARK: Course 3, a slippery mountain

extension Stage {
  static let ice: Stage = {
    var land = Land()
    land.cake(0, 14, 19, 0)
    let foot = land.cake(0, -26, 25, 0.55)
    let low = land.cake(0, -28, 18, 4.1)
    let high = land.cake(0, -29, 12.5, 7.9)
    let summit = land.cake(0, -30, 7.5, 11.6)
    land.road(around: low, from: -14, to: -48, rising: 0.55, width: 2.7)
    land.road(around: high, from: 270, to: 200, rising: 4.1, width: 2.5)
    land.road(around: summit, from: 150, to: 50, rising: 7.9, width: 2.3)
    // Floes drift around the mountain, each a little higher than the last.
    let e1 = land.cake(37, -4, 9, 1.4)
    let e2 = land.cake(45, -29, 8.5, 3)
    let e3 = land.cake(32, -51, 8, 4.6)
    land.stones(0, e1, [.jelly(0x9defff), .foam])
    let s1 = land.stones(e1, e2, [.foam, .jelly(0x9defff)])
    let s2 = land.stones(e2, e3, [.jelly(0x9defff), .foam])
    land.stones(e3, low, [.foam, .jelly(0x9defff)])
    let w1 = land.cake(-38, -6, 9.5, 1.6)
    let w2 = land.cake(-42, -34, 8, 3.4)
    land.stones(0, w1, [.foam, .jelly(0x9defff), .foam])
    let s3 = land.stones(w1, w2, [.jelly(0x9defff), .foam])
    // Snowdrifts.
    land.hill(9, 10, [5.5, 3.6], on: 0)
    land.cake(-9, 12, 3.8, 2)
    let eastTop = land.hill(39, -4, [5.4, 3.6, 2.2], on: 1.4)
    let westTop = land.cake(-40, -7, 4.2, 3.6)
    let ledge = land.pad(9.5, -15.4, 4.7, .macaron(0xff9ec4), 1.3)
    land.pad(-5, -17.5, 4.7, .foam, 1.2)
    let step = land.pad(-51.8, -38, 5, .foam)
    let secret = land.pad(-55.6, -41.3, 7, .macaron(0xffd24f), 1.5)

    land.foe(.mochi, 0, 8, 2.6)
    land.foe(.konpeito, 34, 1.5, 1)
    land.foe(.mochi, 46, -31, 2.4)
    land.foe(.konpeito, 32, -52, 1.6)
    land.iron(6, -13, .init(2, 0.2))
    land.foe(.mochi, -42, -33, 2.4)
    land.ghost(over: s1[1])
    land.foe(.mochi, -8, 22, 2.2)
    land.foe(.konpeito, 10, 20, 1.4)
    land.iron(13, -8, .init(2.4, -0.8))
    land.foe(.mochi, -33, -1, 1.6)
    land.ghost(over: s2[0])
    land.ghost(over: s3[1])
    land.foe(.mochi, 14.8, -30, 0.9)
    land.foe(.konpeito, 4, -19, 0.5)

    land.tree(0x83d9f1, [(5, 29), (-13, 24), (-16, 8), (33, -9), (50, -25), (28, -55), (-45, -38.5)])
    land.tree(0xffffff, [(-5, 29), (14, 22), (15.5, 5), (-3, 1), (43, -35), (36, -47), (-32, -10)])
    land.tree(0xc9e6ff, [(21, -18), (-22, -20), (-23, -30), (22, -36), (3.4, -35.4), (-3.4, -35.4)])
    _ = foot
    return Stage(
      id: .ice, name: "しゃりしゃりアイス山", intro: "氷はつるつる！ 早めにブレーキして頂上へ登ろう",
      price: 2,
      theme: Theme(
        sea: 0x8fc4ee, foam: 0xeefaff, sky: 0xc3d4fb, haze: 0xe6eeff, hills: [0xd8e8fb, 0xb9d3f4],
        cakes: [0xc5d7ee, 0xb6c8e8, 0xd6dff2], icing: [0xf2fbff, 0xbfeaff, 0xd9d6ff, 0xffe3f1],
        sun: 0xf4f6ff, shade: 0xd8e4ff, weather: .snow),
      spawn: .init(0, 28), surfaces: land.surfaces, drops: [eastTop, e3, westTop, w2, ledge],
      foes: land.foes, trees: land.trees, goal: .star, summit: summit, secret: secret,
      paths: [
        [.init(0, 25), .init(0, 12)], [.init(0, 4), .init(-4, -8)], [.init(10, 15), .init(17, 8)],
        [.init(-12, 17), .init(-17, 7)],
      ], grip: 4.6)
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

    land.iron(1, 17, .init(2.4, 0))
    land.foe(.konpeito, -10, -4, 1.4)
    land.foe(.mochi, -29, -2, 2)
    land.foe(.konpeito, 29, -3, 1)
    land.iron(-25, -34, .init(1.6, 1.2))
    land.foe(.mochi, 24, -35, 1.8)
    land.foe(.konpeito, 5.8, -52, 0.8)
    land.ghost(over: d[1])
    land.ghost(over: e[1])
    land.foe(.mochi, 5.5, 25, 2)
    land.foe(.mochi, 14.5, -15, 1.4)
    land.foe(.konpeito, -14.6, -17, 1)
    land.ghost(over: b[1])
    land.ghost(over: c[1])
    land.foe(.mochi, -5.8, -51.8, 1)

    land.tree(0xffb248, [(-9, 28), (-42, -2), (40, 0), (-36, -33), (35, -32), (14, -4)])
    land.tree(0xff849d, [(9, 29), (-34, 1), (28, -11), (-23, -43), (23, -44), (-14, -6)])
    land.tree(0xffd08a, [(10.5, 17), (-30, -13), (6, -60.5), (-6, -60.5), (12, -24.5)])
    return Stage(
      id: .chocolate, name: "とろとろチョコ火山", intro: "あつあつチョコの海！ 落ちるとハートが減るよ",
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
      drops: [westTop, eastTop, westPeak, eastPeak, northTop],
      foes: land.foes, trees: land.trees, goal: .star, summit: summit, secret: secret,
      paths: [
        [.init(0, 28), .init(0, 10.5)], [.init(0, 2), .init(4, -2)],
        [.init(-12, -11), .init(-16, -10)], [.init(13, -10.5), .init(16, -10)],
      ], scalding: true)
  }()
}

// MARK: Course 5, light as candyfloss

extension Stage {
  static let night: Stage = {
    var land = Land()
    land.cake(0, 20, 13, 1)
    let west = land.cake(-31, 4, 11, 3)
    let east = land.cake(31, 4, 11, 3.4)
    let middle = land.cake(0, -13, 12, 5.2)
    let northWest = land.cake(-34, -33, 11, 7.4)
    let northEast = land.cake(34, -34, 11, 7.8)
    let north = land.cake(0, -51, 12, 11)
    let court = land.cake(0, -84, 12.5, 14.1)
    let summit = land.cake(0, -84, 7.15, 14.6)
    let puff = Footing.jelly(0x8fb4ff), plum = Footing.jelly(0xd58bff)
    land.stones(0, west, [puff, .foam])
    land.stones(0, east, [puff, .foam])
    let a = land.stones(0, middle, [puff, puff])
    let b = land.stones(west, northWest, [.foam, plum, .foam])
    let c = land.stones(east, northEast, [.foam, plum, .foam])
    let d = land.stones(northWest, north, [plum, .foam, plum])
    let e = land.stones(northEast, north, [plum, .foam, plum])
    let f = land.stones(north, court, [.pudding, puff])
    // Towers that suit long, floating jumps.
    land.cake(6.5, 18, 3.4, 3.6)
    let westTop = land.cake(-33, 3, 4, 6.2)
    let eastTop = land.hill(33, 3, [6, 4.2, 2.6], on: 3.4)
    let middleTop = land.cake(0, -15, 4.4, 8.2)
    let westPeak = land.hill(-36, -35, [6, 4.2, 2.6], on: 7.4)
    let eastPeak = land.cake(36, -36, 4, 11)
    land.hill(0, -53, [5.5, 3.6], on: 11)
    let step = land.pad(-49.6, -36.5, 9.6, .foam)
    let secret = land.pad(-54.9, -32.7, 12.2, .macaron(0xffd24f), 1.6)

    land.foe(.mochi, -5, 17, 2.4)
    land.foe(.konpeito, -26, 9, 1.4)
    land.foe(.mochi, 26, 9, 2)
    land.iron(0, -5.5, .init(3, 0))
    land.ghost(over: b[1])
    land.ghost(over: c[1])
    land.foe(.mochi, -28, -29, 2)
    land.foe(.konpeito, 29, -30, 1.2)
    land.foe(.konpeito, 7.5, -47, 1.2)
    land.foe(.mochi, -8, -16, 1.6)
    land.ghost(over: d[1])
    land.ghost(over: e[1])
    land.foe(.mochi, -7.5, -48, 1.6)
    land.iron(0, -74.2, .init(2.4, 0))

    land.tree(0xba94ef, [(-8, 27), (-38, 9), (38, 10), (-41, -28), (9, -20), (8, -58.5), (-4.86, -88.25)])
    land.tree(0x83d9f1, [(9, 27), (-26, -3), (26, -3), (41, -29), (-9, -8), (-8, -58.5), (4.86, -88.25)])
    land.tree(0xffb0dc, [(-10, 13), (-31, 13), (31, 13.5), (-30, -41), (29, -41), (9, -7.5)])
    return Stage(
      id: .night, name: "ふわふわ星空の城", intro: "体がふわふわ！ 星空の頂上でカチコチ王と決着だ",
      price: 7,
      theme: Theme(
        sea: 0x4a4391, foam: 0x8d83d8, sky: 0x2c2a66, haze: 0x5b51a3, cloud: 0x8f86d6,
        hills: [0x564cA0, 0x6a5cb8], cakes: [0xa08bd0, 0x8f7cc6, 0xb79bd8],
        icing: [0x9fb4ff, 0xe3a8ff, 0x8fe0ff, 0xffb0dc], sun: 0xdfe3ff, shade: 0xb9b4ff,
        brightness: 0.86, weather: .stars),
      spawn: .init(0, 29), surfaces: land.surfaces,
      movers: [
        a[0]: .init(sway: .init(1.8, 0, 0), period: 5.6), a[1]: .init(sway: .init(0, 1, 0), period: 5),
        b[1]: .init(sway: .init(0, 1.2, 0), period: 5), c[1]: .init(sway: .init(2, 0, 0), period: 5),
        d[1]: .init(sway: .init(0, 0, 1.8), period: 5), e[1]: .init(sway: .init(0, 1.2, 0), period: 5),
        f[1]: .init(sway: .init(2, 0, 0), period: 5.2),
      ],
      drops: [westTop, eastTop, middleTop, westPeak, eastPeak],
      foes: land.foes, trees: land.trees, goal: .king, summit: summit, secret: secret,
      paths: [
        [.init(0, 26), .init(0, 9)], [.init(-5, 22), .init(-11.5, 15)], [.init(4, 23), .init(11.5, 15)],
        [.init(0, -60), .init(0, -62)], [.init(0, -73), .init(0, -76)],
      ], gravity: 15, floating: true, fury: 1.2)
  }()
}
