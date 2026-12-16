import SceneKit

// A tile describes both the pigment and the height of the same pores or scratches.
// All instances use the same three maps. Nothing is sampled on the CPU during play.
final class SurfaceGrain {
  static let sponge = SurfaceGrain(.sponge)
  static let sugar = SurfaceGrain(.sugar)
  static let steel = SurfaceGrain(.steel)
  private enum Kind { case sponge, sugar, steel }
  private static let width = 256
  private(set) var relief: [Float]
  private(set) var light: [Float]

  private init(_ kind: Kind) {
    let n = Self.width
    var state: UInt32 = 5_160_417
    func random() -> Float {
      state = state &* 1_664_525 &+ 1_013_904_223
      return Float(state >> 8) / 16_777_216
    }
    var heights = [Float](repeating: 0, count: n * n)
    var tone = heights
    for i in heights.indices {
      let noise = random() - 0.5
      heights[i] = noise * (kind == .sugar ? 0.035 : 0.14)
      tone[i] = 0.98 + heights[i] * 0.25
    }
    if kind == .steel {
      for _ in 0..<114 {
        let x = Int(random() * Float(n))
        let y = Int(random() * Float(n))
        let length = Int(random() * 51) + 4
        let slope = (random() - 0.47) * 1.12
        for k in 0..<length {
          let i = ((y + Int(Float(k) * slope)) & (n - 1)) * n + ((x + k) & (n - 1))
          let d = sin(Float(k) * Float.pi / Float(length))
          heights[i] -= d * 0.34
          tone[i] -= d * 0.24
        }
      }
    } else {
      for _ in 0..<(kind == .sugar ? 1700 : 880) {
        let x = Int(random() * Float(n))
        let y = Int(random() * Float(n))
        let w = 1.1 + (kind == .sugar ? 1.75 : 7.9) * pow(random(), 3)
        let h = w * (0.5 + random() * 0.7)
        let depth = (kind == .sugar ? 0.09 : 0.66) * (0.4 + random() * 0.6)
        for v in -Int(h)...Int(h) {
          for u in -Int(w)...Int(w) {
            let r2 = Float(u * u) / (w * w) + Float(v * v) / (h * h)
            guard r2 < 1 else { continue }
            let i = ((y + v) & (n - 1)) * n + ((x + u) & (n - 1))
            let pit = (1 - r2) * depth
            heights[i] -= pit
            tone[i] *= 1 - pit * 0.85
          }
        }
      }
    }
    relief = heights
    light = tone
  }

  #if os(iOS)
    private lazy var colorMap = image(normal: false)
    private lazy var bumpMap = image(normal: true)

    private func image(normal: Bool) -> UIImage {
      let n = Self.width
      var bytes = [UInt8]()
      bytes.reserveCapacity(n * n * 4)
      func at(_ x: Int, _ y: Int) -> Float { relief[(y & (n - 1)) * n + (x & (n - 1))] }
      for y in 0..<n {
        for x in 0..<n {
          let c: Point
          if normal {
            let v = Point(at(x - 1, y) - at(x + 1, y), at(x, y + 1) - at(x, y - 1), 0.72)
            c = simd_normalize(v) * 0.5 + Point(repeating: 0.5)
          } else {
            c = Point(repeating: sqrt(max(0, light[y * n + x])))
          }
          for i in 0..<3 { bytes.append(UInt8(clamping: Int(c[i] * 255))) }
          bytes.append(255)
        }
      }
      let colorSpace = CGColorSpace(name: normal ? CGColorSpace.linearSRGB : CGColorSpace.sRGB)!
      let provider = CGDataProvider(data: Data(bytes) as CFData)!
      let img = CGImage(
        width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * n,
        space: colorSpace,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
      return UIImage(cgImage: img)
    }

    func apply(to m: SCNMaterial, channel: Int = 0, repeatX: Float = 1, repeatY: Float = 1) {
      let pigment = channel == 0 ? m.multiply : m.diffuse
      pigment.contents = colorMap
      m.normal.contents = bumpMap
      for slot in [pigment, m.normal] {
        slot.mappingChannel = channel
        slot.contentsTransform = SCNMatrix4MakeScale(repeatX, repeatY, 1)
        slot.wrapS = .repeat
        slot.wrapT = .repeat
        slot.mipFilter = .linear
        slot.maxAnisotropy = 4
      }
    }
  #endif
}

extension Finish {
  var micro: SurfaceGrain? {
    switch self {
    case .biscuit, .crumb: return .sponge
    case .mallow, .berry, .icing, .wax: return .sugar
    default: return nil
    }
  }
  func detailUV(_ p: Point) -> SIMD2<Float> {
    let scale: Float = self == .biscuit ? 0.75 : 0.48
    return SIMD2(p.x + p.y * 0.57, p.z - p.y * 0.95) * scale
  }
}

enum Bakery {
  #if os(iOS)
    static let sky = Studio.texture(512, 256) { u, v in
      let sky = blend(rgb(0xbde5ff), rgb(0xfff5ec), v * 2.24)
      let floor = blend(rgb(0xf6ad89), rgb(0x67709b), v)
      let light = softbox(u, v)
      let window = max(0, 1 - abs(v - 0.42) * 14)
      return blend(sky, floor, (v - 0.4) * 4) * 0.44 + light * 0.84
        + Point(repeating: window * 0.47)
    }

    static func light(_ scene: SCNScene) {
      scene.lightingEnvironment.contents = sky
      scene.lightingEnvironment.intensity = 1.03
    }
  #endif

  static func metal(_ node: SCNNode, gold: Bool = false) {
    guard let m = node.geometry?.firstMaterial else { return }
    m.lightingModel = .physicallyBased
    m.metalness.contents = gold ? 0.81 : 0.72
    m.roughness.contents = gold ? 0.24 : 0.34
    #if os(iOS)
      SurfaceGrain.steel.apply(to: m)
    #endif
  }

  static func sponge(_ node: SCNNode, radius: Float, height: Float) {
    // The geometry uses a shared paint for plain objects, but every cake has
    // its own circumference, so its texture scale belongs on a private copy.
    guard let m = node.geometry?.firstMaterial?.copy() as? SCNMaterial else { return }
    node.geometry?.materials = [m]
    m.shininess = 0.06
    m.specular.intensity = 0.07
    #if os(iOS)
      SurfaceGrain.sponge.apply(
        to: m, repeatX: round(2 * .pi * radius / 2.04), repeatY: height / 2.04)
    #endif
  }
}

extension Skin {
  @discardableResult
  func mount(on parent: SCNNode, at p: Point = .zero) -> SCNNode {
    let mesh = geometry(pressed: false)
    mesh.materials = [surface()]
    let part = SCNNode(geometry: mesh)
    part.simdPosition = p
    parent.addChildNode(part)
    return part
  }

  // A star-tip nozzle twists and tapers as it lifts off the cake.
  mutating func rosette(
    at origin: Point, radius: Float, height: Float, twist: Float, color: Point, sides: Int = 24
  ) {
    let profile: [(Float, Float)] = [
      (0.03, 0), (0.76, 0.04), (0.94, 0.13), (1, 0.23), (0.99, 0.32),
      (0.84, 0.5), (0.63, 0.68), (0.33, 0.82), (0.14, 0.92), (0.008, 1),
    ]
    rings(sides, rows: profile.count) { i, a in
      let (r, t) = profile[i]
      let ridge = cos(6 * a - 9 * t + twist)
      let p = ring(radius * r * (1 + 0.17 * ridge), height * t, a)
      let curl = ring(radius * 0.39 * t * t * t, 0, twist + t * 1.6)
      let shade = 0.81 + 0.108 * ridge + 0.16 * t
      return (origin + p + curl, color * shade)
    }
  }

  mutating func strawberry(at p: Point, size: Float) {
    rings(28, rows: 15) { i, a in
      let h = Float(i) / 14
      let r = sqrt(max(0.0001, 1 - pow(2 * h - 1, 2))) * (0.86 - 0.39 * h)
      let c = blend(rgb(0xb91143), rgb(0xff5562), h * 1.5)
      return (p + ring(r * size, 1.54 * h * size, a), c)
    }
    for i in 0..<23 {
      let h = 0.19 + 0.69 * Float(i) / 23
      let r = sqrt(1 - pow(2 * h - 1, 2)) * (0.86 - 0.39 * h)
      bead(
        p + ring(size * r, 1.54 * h * size, Float(i) * 2.39996), Point(0.039, 0.078, 0.039) * size,
        rgb(0xffdc94), sides: 6)
    }
    for i in 0..<5 {
      let a = Float(i) * 1.25664
      bead(
        p + ring(0.37 * size, 0.112 * size, a), Point(0.255, 0.119, 0.257) * size, rgb(0x6aae4e),
        sides: 8)
    }
  }
}

extension Bakery {
  static func cake(on group: SCNNode, radius: Float, icing: Int, index: Int, toppings: Bool = true) {
    let top = rgb(icing)
    var glaze = Skin(.icing)
    let count = Int(radius * 5.4)
    let profile: [(Float, Float)] = [
      (-0.32, -0.31), (-0.07, -0.49), (0.025, -0.46),
      (0.05, -0.34), (0.036, -0.18), (-0.014, -0.077), (-0.104, -0.017), (-0.23, 0),
    ]
    glaze.rings(count * 8, rows: profile.count + 5) { i, a in
      if i >= profile.count {
        let r = max(0.002, (radius - 0.23) * (1 - Float(i - profile.count + 1) / 5))
        return (ring(r, 0, a), blend(top, rgb(0xfff3de), 0.09 * (1 - r / radius)))
      }
      let (radial, y) = profile[i]
      let drip = pow(0.5 + 0.5 * cos(Float(count) * a), 1.8) * (0.25 + 0.16 * cos(a * 9))
      let c = blend(top * 0.72, top, Float(i) / 5)
      return (ring(radius + radial, y - drip * max(0, 1 - Float(i) / 4), a), c)
    }
    glaze.mount(on: group)
    guard toppings else { return }
    var whipped = Skin(.cream)
    var berries = Skin(.berry)
    let slices = Int(radius * 3.75)
    for i in 0..<slices {
      let a = Float(i) * 2 * .pi / Float(slices) + Float(index) * 0.54
      let edge = ring(radius - 0.17, -0.06, a)
      if i % 4 == 1 {
        berries.strawberry(at: edge, size: 0.30)
      } else {
        whipped.rosette(at: edge, radius: 0.264, height: 0.385, twist: 2 * a, color: rgb(0xfff6df))
      }
    }
    whipped.mount(on: group)
    berries.mount(on: group)
  }

  // Wide shadows at the cheek and lower contour keep the white face legible
  // in the sunlight. The upper part of the pear-shaped body tucks into the hood.
  static func mallow(on parent: SCNNode, face: Bool) {
    var shape = Skin(.mallow)
    shape.rings(64, rows: 35) { i, a in
      let t = Float(i) / 34
      let h = sin((t - 0.5) * 3.14)
      let r = pow(max(0.0001, 1 - h * h), face ? 0.445 : 0.4)
      let width: Float = face ? 0.572 * (1 - 0.083 * h) : 0.361 * (1 - 0.20 * h)
      let x = width * r * sin(a)
      let z = r * cos(a) * (face ? 0.354 : 0.32)
      let y = h * (face ? 0.454 : 0.368)
      let blush = exp(-155 * (pow(abs(x) - 0.349, 2) + pow(y + 0.1, 2)))
      var c = blend(rgb(0xffd4c1), rgb(0xfff9ee), t * 2.8)
      if face && z > 0 { c = blend(c, rgb(0xff8292), 0.81 * blush) }
      return (Point(x, y, z), c)
    }
    shape.mount(on: parent, at: face ? .init(0, -0.035, 0.354) : .init(0, 0.382, -0.146))
  }

  static func hood(on head: SCNNode) {
    var fabric = Skin(.berry)
    var seeds = Skin(.cream)
    // Model the dents directly in the hood so their highlight follows the head.
    func seed(_ h: Float, _ a: Float, _ inset: Float) -> Point {
      let r = sqrt(max(0.0001, 1 - h * h)) * (1 - 0.054 * h) - inset
      return Point(0.646 * r * sin(a), 0.59 * h, 0.585 * r * cos(a))
    }
    var centers = [Point]()
    for row in 0..<4 {
      let h = Float(row) * 0.338 - 0.516
      for column in 0..<8 {
        let a = 1.38 + Float(column) * 0.463 + Float(row % 2) * 0.219
        centers.append(seed(h, a, 0))
        seeds.bead(seed(h, a, 0.017), .init(0.027, 0.046, 0.028), rgb(0xffdd89), sides: 10)
      }
    }
    fabric.rings(104, rows: 57) { i, a in
      let h = sin((Float(i) / 56 - 0.5) * 3.14)
      let normal = seed(h, a, 0)
      var dent: Float = 0
      if normal.z < 0.27 {
        for center in centers {
          let d = normal - center
          let q = (d.x * d.x + d.z * d.z) * 464 + d.y * d.y * 218
          if q < 6 { dent = max(dent, exp(-q)) }
        }
      }
      let c = blend(rgb(0xb11e58), rgb(0xff4962), (h + 0.87) * 0.69)
      return (seed(h, a, 0.046 * dent), c * (1 - 0.35 * dent))
    }
    fabric.mount(on: head)
    seeds.mount(on: head)
    var leaves = Skin(.icing)
    for i in 0..<6 {
      let a = Float(i) * 1.0472 + 0.2
      let east = ring(1, 0, a + .pi / 2)
      let up = Point(0, 1, 0)
      leaves.rings(12, rows: 13) { i, theta in
        let t = Float(i) / 12
        let w = pow(max(0.001, sin(.pi * t)), 0.87)
        let center = ring(0.43 * t, 0.606 - 0.14 * t * t + 0.022 * sin(5 * t), a)
        let v = east * (sin(theta) * w * 0.116) - up * (cos(theta) * w * 0.057)
        return (center + v, blend(rgb(0x379465), rgb(0x9adc49), t))
      }
    }
    leaves.mount(on: head)
  }

  static func sundae(on parent: SCNNode, flavor: Int) {
    var soft = Skin(.icing)
    let tint = rgb(flavor)
    soft.rosette(
      at: Point(0, 1.32, 0), radius: 1.22, height: 2.14, twist: 0.81, color: tint, sides: 48)
    var topping = Skin(.berry)
    topping.strawberry(at: Point(0.145, 2.99, -0.16), size: 0.62)
    for i in 0..<18 {
      let a = Float(i) * 2.39996
      let r: Float = 1.02 + 0.094 * cos(a * 6)
      let sprig = ring(r, 1.73 + 0.16 * sin(3 * a), a)
      soft.rosette(
        at: sprig, radius: 0.341, height: 0.55, twist: a, color: blend(tint, rgb(0xfff8d9), 0.39))
    }
    soft.mount(on: parent)
    topping.mount(on: parent)
  }
}

extension Bakery {
  // Whipped matcha from a continuous spiral. The nozzle is narrow at the tip.
  static func matcha(on parent: SCNNode) {
    var swirl = Skin(.icing)
    swirl.rings(56, rows: 58) { i, a in
      let t = Float(i) / 57
      let phase = t * 6.6 * .pi - a
      let ridge = pow((cos(phase) + 1) * 0.5, 0.48)
      let base = 1.18 * pow(max(0.001, 1 - t * t), 0.77)
      let r = base * (0.76 + 0.29 * ridge) * min(1, Float(i) / 2)
      let offset = ring(0.43 * t * t * t, 0, 1.3 + 2.6 * t)
      let color = blend(rgb(0x489f60), rgb(0xbdeb68), 0.34 * ridge + t * 0.66)
      return (ring(r, 1.39 + 2.12 * t, a) + offset, color * (0.8 + 0.2 * ridge))
    }
    var jam = Skin(.berry)
    jam.strawberry(at: .init(-0.21, 3.27, -0.21), size: 0.45)
    for i in 0..<12 {
      let a = Float(i) * 2 * .pi / 12
      swirl.rosette(
        at: ring(0.935, 1.34, a), radius: 0.326, height: 0.49, twist: a, color: rgb(0xfff5d5))
    }
    swirl.mount(on: parent)
    jam.mount(on: parent)
  }

  static func wafer(on group: SCNNode) {
    var crust = Skin(.biscuit)
    crust.rings(32, rows: 32) { i, a in
      let t = Float(i) / 31
      let stripe = sin(a * 2 + t * 23)
      let color = blend(rgb(0xc76b35), rgb(0xffce7c), stripe * 4 + 0.5)
      return (ring(0.195, 1.85 * t, a), color)
    }
    crust.mount(on: group)
  }

  static func decorateTower(_ parent: SCNNode) {
    var cream = Skin(.cream)
    var fruit = Skin(.berry)
    for i in 0..<17 {
      let a = Float(i) * 2 * .pi / 17
      cream.rosette(
        at: ring(1.053, 3.43, a), radius: 0.225, height: 0.31, twist: a, color: rgb(0xfff4d1))
    }
    fruit.strawberry(at: Point(0, 4.84, 0), size: 0.45)
    for i in 0..<24 {
      let a = Float(i) * 2 * .pi / 24
      let c = i % 2 == 0 ? 0xffc69c : 0xff8091
      cream.bead(ring(1.16, 0.146, a), .init(0.175, 0.15, 0.175), rgb(c), sides: 10)
    }
    cream.mount(on: parent)
    fruit.mount(on: parent)
  }
}
