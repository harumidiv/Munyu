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
  /// Where to come back to when the centre of a checkpoint is occupied.
  var returns = [Int: GroundPoint]()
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

// MARK: Course 1, the windmill island

extension Stage {
  static let island: Stage = {
    var trees = [Tree]()
    for side: Float in [-1, 1] {
      trees += [
        .init(side * 4.2, 8.35, on: 0, 0x64ba62), .init(side * 2.76, 3.62, on: 0, 0x62bc75),
        .init(side * 4.86, -29.65, on: 6, 0xff909c), .init(side * 2.6, -13.83, on: 20, 0xffaec1),
      ]
    }
    trees += [
      .init(-11.15, 6.2, on: 1, 0xffbf58), .init(-10.9, -3.3, on: 4, 0x7bcb60),
      .init(-8.14, -5.95, on: 4, 0xff879e), .init(11.8, 5.34, on: 2, 0x66c9a4),
      .init(10.9, -4.97, on: 5, 0x52bcae),
    ]
    let orchards: [(Int, Float, Float, Float, Int)] = [
      (16, -21.6, 6.3, -1, 0xffb248), (17, 22, 6.2, 1, 0x83d9f1),
      (18, -19.5, -8.25, -1, 0xff849d), (19, 19.5, -8.25, 1, 0xba94ef),
    ]
    for (i, x, z, side, color) in orchards {
      for (dx, dz): (Float, Float) in [(3.12, 0.72), (1.9, -2.5), (-1.78, 2.75)] {
        trees.append(.init(x + side * dx, z + dz, on: i, color))
      }
    }
    return Stage(
      id: .island, name: "しずくの島", intro: "カチコチ王が風車を止めた！ 金のしずくを5つ集めよう",
      spawn: .init(0, 11.45), surfaces: islandSurfaces, drops: [8, 16, 18, 17, 19],
      foes: islandFoes, trees: trees, goal: .king, summit: 6, secret: 36,
      returns: [2: .init(-1.52, 0), 6: .init(0, 5.35)])
  }()

  private static let islandSurfaces: [IslandSurface] = [
    .init(center: .init(0, 6.6), radius: 7.1, height: 0),
    .init(center: .init(-8.9, 5.35), radius: 4.12, height: 0.12),
    .init(center: .init(9.9, 5.4), radius: 4.12, height: 0.26),
    .init(center: .init(0, 0), radius: 3.35, height: 1.85),
    .init(center: .init(-8.8, -4.2), radius: 3.97, height: 2.25),
    .init(center: .init(9.2, -4.2), radius: 3.97, height: 1.84),
    .init(center: .init(0, -25.4), radius: 7.15, height: 7.06),
    .init(center: .init(6.15, 5.4), radius: 2.05, height: 0.28, bridge: true),
    .init(center: .init(0, 5.85), radius: 1.46, height: 0.58, candy: .macaron(0xff83a6)),
    .init(center: .init(-8.8, 1), radius: 1.13, height: 0.84, candy: .pudding),
    .init(center: .init(9.75, 4.65), radius: 1.25, height: 0.86, candy: .wax),
    .init(center: .init(9.55, 0.85), radius: 1.29, height: 0.98, candy: .foam),
    .init(center: .init(-4.38, -1.85), radius: 1.22, height: 2.48, candy: .slime(0x61e6a2)),
    .init(center: .init(4.62, -1.75), radius: 1.17, height: 2.35, candy: .jelly(0x3cc5ff)),
    .init(center: .init(0, -2.03), radius: 1.14, height: 2.48, candy: .jelly(0xff9960)),
    .init(center: .init(0, -5.41), radius: 1.46, height: 3.76, candy: .macaron(0xac85ee)),
    // Four orchards at the far ends of two loops, then the last rest stop.
    .init(center: .init(-21.6, 6.3), radius: 4.7, height: 1.55),
    .init(center: .init(22, 6.2), radius: 4.7, height: 1.67),
    .init(center: .init(-19.5, -8.25), radius: 4.88, height: 3.75),
    .init(center: .init(19.5, -8.25), radius: 4.88, height: 3.65),
    .init(center: .init(0, -12.4), radius: 4.02, height: 4.88),
    // Toasted custard on the west route, soda and mint on the east.
    .init(center: .init(-15.05, 5.92), radius: 1.24, height: 0.86, candy: .pudding),
    .init(center: .init(15.57, 5.47), radius: 1.20, height: 1.02, candy: .jelly(0x3cc5ff)),
    .init(center: .init(-22.55, -0.15), radius: 1.44, height: 2.36, candy: .macaron(0xff83a6)),
    .init(center: .init(-21.63, -3.05), radius: 1.20, height: 3.02, candy: .slime(0x61e6a2)),
    .init(center: .init(22.06, -0.14), radius: 1.25, height: 2.41, candy: .foam),
    .init(center: .init(21.55, -3.11), radius: 1.23, height: 3.03, candy: .jelly(0x3cc5ff)),
    .init(center: .init(-13.85, -6.29), radius: 1.22, height: 3.02, candy: .wax),
    .init(center: .init(14.15, -6.17), radius: 1.20, height: 2.8, candy: .pudding),
    .init(center: .init(0, -7.91), radius: 1.16, height: 4.29, candy: .jelly(0x3cc5ff)),
    .init(center: .init(0, -17.18), radius: 1.27, height: 5.53, candy: .pudding),
    // Sloping shortcuts from both inner orchards to the windmill path.
    .init(center: .init(-6.8, -9.45), radius: 1.2, height: 3.35, candy: .jelly(0xff9960)),
    .init(center: .init(-4.56, -11.8), radius: 1.25, height: 4.1, candy: .foam),
    .init(center: .init(7.31, -9.44), radius: 1.26, height: 2.97, candy: .slime(0x61e6a2)),
    .init(center: .init(4.72, -11.5), radius: 1.22, height: 3.93, candy: .wax),
    // A lone macaron behind the windmill path, for those who look back.
    .init(center: .init(9.2, -14.1), radius: 1.2, height: 5, candy: .foam),
    .init(center: .init(13.6, -17.2), radius: 1.5, height: 6.6, candy: .macaron(0xffd24f)),
  ]

  // The order is the bit order of the saved progress. Only append to it.
  private static let islandFoes: [FoeSpot] = [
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

// MARK: Course 2, everything moves

extension Stage {
  static let jelly = Stage(
    id: .jelly, name: "ぷるぷるゼリー渓谷", intro: "動くゼリーに飛び乗って、谷のてっぺんを目指そう！",
    price: 1,
    theme: Theme(
      sea: 0xb79bf2, foam: 0xe6d6ff, sky: 0xffc9e3, haze: 0xffe2ee, hills: [0xc9a2ee, 0xf3a6cf],
      cakes: [0xd78fb0, 0xc58bd0, 0xe8a5b7], icing: [0x8fe3d0, 0xb9a5ff, 0x7fd4ff, 0xffa9cf],
      sun: 0xfff0e6),
    spawn: .init(0, 11.5),
    surfaces: [
      .init(center: .init(0, 8), radius: 6, height: 0),
      .init(center: .init(-12, 4), radius: 4, height: 1),
      .init(center: .init(12, 3), radius: 4, height: 1.2),
      .init(center: .init(0, -1.2), radius: 1.35, height: 0.9, candy: .jelly(0x3cc5ff)),
      .init(center: .init(0, -8), radius: 4.3, height: 2.2),
      .init(center: .init(-12, -3), radius: 1.35, height: 2.2, candy: .jelly(0xff9960)),
      .init(center: .init(-12.5, -10.5), radius: 3.8, height: 4.6),
      .init(center: .init(12, -3.5), radius: 1.35, height: 2.2, candy: .jelly(0xd27bff)),
      .init(center: .init(13, -11), radius: 3.8, height: 4),
      .init(center: .init(6.3, -13.3), radius: 1.25, height: 4.6, candy: .slime(0x61e6a2)),
      .init(center: .init(-6.2, -13.4), radius: 1.25, height: 5, candy: .pudding),
      .init(center: .init(0, -18.5), radius: 4.6, height: 6),
      .init(center: .init(-19.5, -8.5), radius: 1.3, height: 6.2, candy: .foam),
      .init(center: .init(-23, -4.2), radius: 1.5, height: 8, candy: .macaron(0xffd24f)),
    ],
    movers: [
      3: .init(sway: .init(2.2, 0, 0), period: 5.5), 5: .init(sway: .init(0, 1.1, 0), period: 5),
      7: .init(sway: .init(1.7, 0, 0), period: 4.6), 10: .init(sway: .init(0, 0.5, 0.5), period: 4),
    ],
    drops: [1, 2, 4, 6, 8],
    foes: [
      .init(surface: 0, center: .init(-2.4, 7), kind: .sweet(.mochi, roam: 1.3)),
      .init(surface: 1, center: .init(-12.8, 5.2), kind: .sweet(.mochi, roam: 1.1)),
      .init(surface: 2, center: .init(12.8, 4.3), kind: .sweet(.konpeito, roam: 0.7)),
      .init(surface: 4, center: .init(1.2, -9.4), kind: .sweet(.mochi, roam: 1.3)),
      .init(surface: 6, center: .init(-13.4, -11.8), kind: .sweet(.konpeito, roam: 0.6)),
      .init(surface: 8, center: .init(13.8, -12.2), kind: .sweet(.mochi, roam: 1.1)),
      .init(surface: 9, center: .init(6.3, -13.3), kind: .sweet(.ghost, roam: 1.8)),
      .init(surface: 11, center: .init(0, -16.6), kind: .iron(.init(2, 0))),
    ],
    trees: [
      .init(4.1, 8.8, on: 0, 0xba94ef), .init(-4.5, 9.6, on: 0, 0x83d9f1),
      .init(-14.9, 3, on: 1, 0xff909c), .init(14.8, 2, on: 2, 0x83d9f1),
      .init(-2.9, -9.4, on: 4, 0xffaec1), .init(15.6, -9.6, on: 8, 0xba94ef),
      .init(-2.8, -20.8, on: 11, 0xff849d), .init(2.8, -20.8, on: 11, 0xff849d),
    ],
    goal: .star, summit: 11, secret: 13)
}

// MARK: Course 3, a slippery spiral

extension Stage {
  static let ice: Stage = {
    let axis = GroundPoint(0, -8)
    func spoke(_ degrees: Float, _ radius: Float) -> GroundPoint {
      let a = degrees * .pi / 180
      return axis + GroundPoint(sin(a), cos(a)) * radius
    }
    var surfaces: [IslandSurface] = [.init(center: spoke(0, 12), radius: 5, height: 0)]
    for (i, r): (Int, Float) in [3.4, 2.6, 3.4, 2.4, 3.4, 2.6, 3, 3.4].enumerated() {
      surfaces.append(
        .init(center: spoke(Float(i + 1) * 40, 12), radius: r, height: Float(i + 1) * 1.2))
    }
    surfaces += [
      .init(center: axis, radius: 4.5, height: 11.4),
      .init(center: spoke(320, 6.55), radius: 1.25, height: 10.3, candy: .foam),
      .init(center: spoke(160, 17), radius: 1.3, height: 5.8, candy: .jelly(0x9defff)),
      .init(center: spoke(160, 22.2), radius: 1.5, height: 7.4, candy: .macaron(0xffd24f)),
    ]
    return Stage(
      id: .ice, name: "しゃりしゃりアイス山", intro: "氷はつるつる！ 早めにブレーキして頂上へ登ろう",
      price: 2,
      theme: Theme(
        sea: 0x8fc4ee, foam: 0xeefaff, sky: 0xc3d4fb, haze: 0xe6eeff, hills: [0xd8e8fb, 0xb9d3f4],
        cakes: [0xc5d7ee, 0xb6c8e8, 0xd6dff2], icing: [0xf2fbff, 0xbfeaff, 0xd9d6ff, 0xffe3f1],
        sun: 0xf4f6ff, shade: 0xd8e4ff, weather: .snow),
      spawn: spoke(0, 15.2), surfaces: surfaces, drops: [2, 3, 4, 5, 7],
      foes: [
        .init(surface: 0, center: spoke(-8, 11), kind: .sweet(.mochi, roam: 1.1)),
        .init(surface: 1, center: spoke(44, 12.8), kind: .sweet(.konpeito, roam: 0.6)),
        .init(surface: 3, center: spoke(124, 12.9), kind: .sweet(.mochi, roam: 1)),
        .init(surface: 5, center: spoke(204, 12.9), kind: .sweet(.konpeito, roam: 0.6)),
        .init(surface: 6, center: spoke(240, 12), kind: .iron(.init(0.9, 0.5))),
        .init(surface: 8, center: spoke(324, 12.9), kind: .sweet(.mochi, roam: 1)),
        .init(surface: 10, center: spoke(320, 6.55), kind: .sweet(.ghost, roam: 1.8)),
      ],
      trees: [
        .init(-3.6, 5.4, on: 0, 0x83d9f1), .init(3.6, 5.4, on: 0, 0xffffff),
        .init(spoke(46, 9.7).x, spoke(46, 9.7).y, on: 1, 0x83d9f1),
        .init(spoke(112, 10.4).x, spoke(112, 10.4).y, on: 3, 0xffffff),
        .init(spoke(192, 10.4).x, spoke(192, 10.4).y, on: 5, 0x83d9f1),
        .init(2.6, -10.2, on: 9, 0xffffff), .init(-2.6, -10.2, on: 9, 0xffffff),
      ],
      goal: .star, summit: 9, secret: 12, grip: 4.6)
  }()
}

// MARK: Course 4, hot chocolate

extension Stage {
  static let chocolate = Stage(
    id: .chocolate, name: "とろとろチョコ火山", intro: "あつあつチョコの海！ 落ちるとハートが減るよ",
    price: 4,
    theme: Theme(
      sea: 0x6b2f1c, foam: 0xd9793b, sky: 0xffb27a, haze: 0xffc99a, cloud: 0xffe0c2,
      hills: [0x8a4a35, 0xa35a3c], cakes: [0x7a4630, 0x8d5336, 0x6a3b2b],
      icing: [0xd98b4f, 0xf2b066, 0xb9653f, 0xffc98c], sun: 0xffdcb0, shade: 0xffd9cf,
      weather: .embers),
    spawn: .init(0, 13.2),
    surfaces: [
      .init(center: .init(0, 10), radius: 5.5, height: 0.4),
      .init(center: .init(0, 1.6), radius: 1.35, height: 0.95, candy: .pudding),
      .init(center: .init(0, -5), radius: 3.6, height: 1.6),
      .init(center: .init(-5.9, -6.5), radius: 1.25, height: 2.2, candy: .wax),
      .init(center: .init(-12, -5), radius: 3.8, height: 3),
      .init(center: .init(5.9, -6.5), radius: 1.25, height: 2.2, candy: .wax),
      .init(center: .init(12, -5), radius: 3.8, height: 3),
      .init(center: .init(-13, -12), radius: 1.35, height: 4.2, candy: .pudding),
      .init(center: .init(-12, -19), radius: 3.9, height: 5.6),
      .init(center: .init(12.5, -12), radius: 1.35, height: 4, candy: .macaron(0xff9d5c)),
      .init(center: .init(12, -19), radius: 3.9, height: 5.4),
      .init(center: .init(-5.6, -20.8), radius: 1.25, height: 6.3, candy: .slime(0xffb347)),
      .init(center: .init(5.6, -20.8), radius: 1.25, height: 6.2, candy: .slime(0xffb347)),
      .init(center: .init(0, -24.6), radius: 4.2, height: 7.2),
      .init(center: .init(0, -37.2), radius: 4.8, height: 10.6),
      .init(center: .init(0, -30.6), radius: 1.3, height: 8.7, candy: .foam),
      .init(center: .init(18.5, -21), radius: 1.25, height: 6.7, candy: .foam),
      .init(center: .init(23, -17), radius: 1.5, height: 8.6, candy: .macaron(0xffd24f)),
    ],
    movers: [
      1: .init(sway: .init(0, 0, 1), period: 4.6), 7: .init(sway: .init(0, 0.9, 0), period: 4.8),
      9: .init(sway: .init(1.6, 0, 0), period: 4.8), 15: .init(sway: .init(0, 0.7, 0), period: 4.4),
    ],
    drops: [2, 4, 6, 8, 10],
    foes: [
      .init(surface: 0, center: .init(0, 8), kind: .iron(.init(2.2, 0))),
      .init(surface: 2, center: .init(1, -6.1), kind: .sweet(.konpeito, roam: 0.7)),
      .init(surface: 4, center: .init(-12.8, -4), kind: .sweet(.mochi, roam: 1.2)),
      .init(surface: 6, center: .init(12.8, -4), kind: .sweet(.konpeito, roam: 0.8)),
      .init(surface: 8, center: .init(-12.6, -20), kind: .iron(.init(1.5, 0.4))),
      .init(surface: 10, center: .init(12.6, -20.2), kind: .sweet(.mochi, roam: 1.1)),
      .init(surface: 13, center: .init(0, -24.2), kind: .sweet(.konpeito, roam: 1.3)),
      .init(surface: 11, center: .init(-5.6, -20.8), kind: .sweet(.ghost, roam: 1.8)),
      .init(surface: 15, center: .init(0, -30.6), kind: .sweet(.ghost, roam: 1.8)),
    ],
    trees: [
      .init(-3.9, 11.6, on: 0, 0xffb248), .init(3.9, 11.6, on: 0, 0xff849d),
      .init(-14.7, -6.2, on: 4, 0xff849d), .init(14.7, -6.2, on: 6, 0xffb248),
      .init(-14.8, -17.8, on: 8, 0xffb248), .init(-2.9, -39.6, on: 14, 0xff849d),
      .init(2.9, -39.6, on: 14, 0xff849d),
    ],
    goal: .star, summit: 14, secret: 17, scalding: true)
}

// MARK: Course 5, light as candyfloss

extension Stage {
  static let night = Stage(
    id: .night, name: "ふわふわ星空の城", intro: "体がふわふわ！ 星空の頂上でカチコチ王と決着だ",
    price: 7,
    theme: Theme(
      sea: 0x4a4391, foam: 0x8d83d8, sky: 0x2c2a66, haze: 0x5b51a3, cloud: 0x8f86d6,
      hills: [0x564cA0, 0x6a5cb8], cakes: [0xa08bd0, 0x8f7cc6, 0xb79bd8],
      icing: [0x9fb4ff, 0xe3a8ff, 0x8fe0ff, 0xffb0dc], sun: 0xdfe3ff, shade: 0xb9b4ff,
      brightness: 0.86, weather: .stars),
    spawn: .init(0, 12.4),
    surfaces: [
      .init(center: .init(0, 9), radius: 5.5, height: 1),
      .init(center: .init(-10.5, 1), radius: 3.6, height: 3),
      .init(center: .init(10.5, 1), radius: 3.6, height: 3.4),
      .init(center: .init(0, -1), radius: 1.4, height: 3, candy: .jelly(0x8fb4ff)),
      .init(center: .init(0, -9), radius: 3.8, height: 5.2),
      .init(center: .init(-14, -7), radius: 1.35, height: 5, candy: .foam),
      .init(center: .init(-13, -16), radius: 3.8, height: 7.4),
      .init(center: .init(14, -7), radius: 1.35, height: 5.4, candy: .foam),
      .init(center: .init(13, -16), radius: 3.8, height: 7.8),
      .init(center: .init(-5.5, -20.5), radius: 1.35, height: 9, candy: .jelly(0xd58bff)),
      .init(center: .init(5.5, -20.5), radius: 1.35, height: 9.2, candy: .jelly(0xd58bff)),
      .init(center: .init(0, -26), radius: 3.8, height: 11),
      .init(center: .init(0, -32), radius: 1.35, height: 12.6, candy: .pudding),
      .init(center: .init(0, -43), radius: 7.15, height: 14.6),
      .init(center: .init(-20, -18), radius: 1.3, height: 10, candy: .foam),
      .init(center: .init(-25, -12), radius: 1.6, height: 12.6, candy: .macaron(0xffd24f)),
    ],
    movers: [
      3: .init(sway: .init(0, 1.1, 0), period: 5.6), 9: .init(sway: .init(1.3, 0, 0), period: 5),
      10: .init(sway: .init(1.3, 0, 0), period: 5, phase: .pi),
      12: .init(sway: .init(2, 0, 0), period: 5.2),
    ],
    drops: [1, 2, 4, 6, 8],
    foes: [
      .init(surface: 0, center: .init(-1.6, 7.6), kind: .sweet(.mochi, roam: 1.2)),
      .init(surface: 1, center: .init(-11.2, 2), kind: .sweet(.konpeito, roam: 0.7)),
      .init(surface: 2, center: .init(11.2, 2), kind: .sweet(.mochi, roam: 1.1)),
      .init(surface: 4, center: .init(0, -8), kind: .iron(.init(1.9, 0))),
      .init(surface: 5, center: .init(-14, -7), kind: .sweet(.ghost, roam: 1.9)),
      .init(surface: 7, center: .init(14, -7), kind: .sweet(.ghost, roam: 1.9)),
      .init(surface: 6, center: .init(-13.6, -17), kind: .sweet(.mochi, roam: 1.1)),
      .init(surface: 8, center: .init(13.6, -17), kind: .sweet(.konpeito, roam: 0.8)),
      .init(surface: 11, center: .init(0, -25.6), kind: .sweet(.konpeito, roam: 1.2)),
    ],
    trees: [
      .init(-3.9, 10.6, on: 0, 0xba94ef), .init(3.9, 10.6, on: 0, 0x83d9f1),
      .init(-12.9, -0.6, on: 1, 0x83d9f1), .init(12.9, -0.6, on: 2, 0xba94ef),
      .init(-4.86, -47.25, on: 13, 0xba94ef), .init(4.86, -47.25, on: 13, 0xba94ef),
    ],
    goal: .king, summit: 13, secret: 15, returns: [13: .init(0, 5.35)], gravity: 15,
    floating: true, fury: 1.2)
}
