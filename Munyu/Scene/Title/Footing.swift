import SceneKit
import simd

// Each layer is drawn in the same coordinate system so the filling, shell and
// toppings stay together when the centre sinks under the character.
enum Footing: Hashable {
  case macaron(Int)
  case pudding, foam, wax
  case jelly(Int)
  case slime(Int)
}

typealias Point = SIMD3<Float>

func rgb(_ hex: Int) -> Point {
  let c = Point(Float(hex >> 16), Float(hex >> 8 & 255), Float(hex & 255)) / 255
  return c * c
}

func blend(_ a: Point, _ b: Point, _ t: Float) -> Point {
  a + (b - a) * min(1, max(0, t))
}

enum Finish {
  case mallow, icing, berry, crumb
  case biscuit, cream, custard, caramel, wax, syrup, gel, film, glint
}

struct Skin {
  let finish: Finish
  var vertices = [Point]()
  var colors = [SIMD4<Float>]()
  var triangles = [UInt32]()

  init(_ finish: Finish) { self.finish = finish }

  // Profiles run from the bottom to the top. Weld the seam so highlights can
  // travel around the whole surface, even on the fluted edges of the mould.
  mutating func rings(_ sides: Int, rows: Int, sample: (Int, Float) -> (Point, Point)) {
    for row in 0..<rows {
      let start = vertices.count
      for i in 0..<sides {
        let (p, c) = sample(row, Float(i) * (2 * .pi / Float(sides)))
        vertices.append(p)
        colors.append(SIMD4(c, 1))
        if row > 0 {
          let a = UInt32(start + i)
          let b = UInt32(start + (i + 1) % sides)
          let n = UInt32(sides)
          triangles.append(contentsOf: [a - n, b - n, a, a, b - n, b])
        }
      }
    }
  }

  mutating func bead(
    _ center: Point, _ scale: Point, _ color: Point, sides: Int = 10, iridescent: Bool = false
  ) {
    let bands = sides / 2
    rings(sides, rows: bands + 1) { row, angle in
      let v = (Float(row) / Float(bands) - 0.5) * 3.14
      let normal = Point(sin(angle) * cos(v), sin(v), cos(angle) * cos(v))
      var shade = color
      if iridescent {
        let band = sin(8 * normal.y + 3 * normal.x + center.z * 5)
        shade = blend(color, rgb(0xffbfea), max(0, band) * 0.7)
        shade = blend(shade, rgb(0x87ffe9), max(0, -band) * 0.68)
      }
      return (center + normal * scale, shade * (0.87 + normal.y * 0.13))
    }
  }

  func positions(pressed: Bool) -> [Point] {
    guard pressed else { return vertices }
    return vertices.map { p in
      let height = max(0, (p.y + 0.56) / 1.12)
      let r2 = p.x * p.x + p.z * p.z
      let contact = exp(-1.55 * r2)
      let bulge = 1 + 0.19 * sin(height * 2.48)
      let sink = height * (0.20 + 0.42 * contact)
      return Point(p.x * bulge, p.y - sink, p.z * bulge)
    }
  }

  func normals(_ points: [Point]) -> [Point] {
    var result = [Point](repeating: .zero, count: points.count)
    for i in stride(from: 0, to: triangles.count, by: 3) {
      let a = Int(triangles[i])
      let b = Int(triangles[i + 1])
      let c = Int(triangles[i + 2])
      let n = simd_cross(points[b] - points[a], points[c] - points[a])
      result[a] += n
      result[b] += n
      result[c] += n
    }
    return result.map { simd_length_squared($0) > 1e-18 ? simd_normalize($0) : Point(0, 1, 0) }
  }
}

func ring(_ radius: Float, _ height: Float, _ angle: Float) -> Point {
  Point(radius * sin(angle), height, radius * cos(angle))
}

extension Footing {
  // Small grains around each foot, a toasted rim, and a thin fruit filling
  // between two piped layers of cream.
  fileprivate static func macaron(_ tint: Point) -> [Skin] {
    var shell = Skin(.biscuit)
    var filling = Skin(.cream)
    var jam = Skin(.syrup)
    let rim = blend(tint, rgb(0xae4238), 0.34)
    let profile: [(Float, Float)] = [
      (0.002, 0.115), (1.26, 0.115), (1.42, 0.13), (1.47, 0.17), (1.49, 0.205),
      (1.45, 0.24), (1.52, 0.26), (1.54, 0.32), (1.51, 0.395), (1.43, 0.46),
      (1.29, 0.505), (1.13, 0.53), (0.94, 0.545), (0.74, 0.552), (0.55, 0.557),
      (0.36, 0.559), (0.18, 0.56), (0.001, 0.56),
    ]
    for side: Float in [-1, 1] {
      shell.rings(112, rows: profile.count) { j, a in
        let i = side > 0 ? j : profile.count - 1 - j
        let (r, h) = profile[i]
        let crumb = sin(a * 41 + Float(i) * 6.7) * cos(a * 17 + side * 4)
        let rough = (2...5).contains(i)
        let noise = rough ? crumb * 0.042 : r * 0.003 * sin(a * 7)
        var color = blend(rim, tint, (h - 0.20) * 5)
        color = blend(color, rgb(0xfff5df), max(0, h - 0.37) * 0.55)
        color *= rough ? 0.76 + 0.21 * crumb : 0.985 + 0.015 * crumb
        return (ring(r + noise, side * h, a), color)
      }
      for i in 0..<86 {
        let a = Float(i) * 2.39996 + side
        let r = 0.018 + 0.029 * abs(sin(a * 9))
        let p = ring(1.475 + 0.024 * cos(a * 15), side * (0.184 + 0.032 * sin(a * 23)), a)
        shell.bead(p, Point(r * 1.4, r, r), blend(rim, tint, abs(cos(a * 4))), sides: 6)
      }
      filling.rings(96, rows: 9) { j, a in
        let t = (Float(j) / 8 - 0.5) * 3.12
        let wave = cos(a * 17 + side)
        let p = ring(
          1.292 + 0.134 * cos(t) + 0.025 * wave, 0.082 * side + 0.079 * sin(t) + 0.012 * sin(5 * a),
          a)
        return (p, rgb(0xfff4d5) * (0.89 + 0.09 * cos(t) + 0.02 * wave))
      }
    }
    jam.rings(96, rows: 7) { i, a in
      let t = (Float(i) / 6 - 0.5) * 3.12
      return (ring(1.31 + 0.10 * cos(t), 0.052 * sin(t) + 0.012 * sin(5 * a), a), rgb(0xb6274e))
    }
    return [shell, filling, jam]
  }

  fileprivate static func flan() -> [Skin] {
    var custard = Skin(.custard)
    var sauce = Skin(.caramel)
    let profile: [(Float, Float)] = [
      (0.001, -0.56), (1.16, -0.56), (1.26, -0.546), (1.30, -0.51),
      (1.31, -0.45), (1.29, -0.34), (1.23, -0.12), (1.17, 0.1), (1.11, 0.32),
      (1.075, 0.45), (1.05, 0.49), (1.01, 0.518), (0.91, 0.51), (0.001, 0.32),
    ]
    func flute(_ a: Float) -> Float { 1 + 0.035 * cos(14 * a) }
    custard.rings(112, rows: profile.count) { i, a in
      let (r, h) = profile[i]
      let gold = blend(rgb(0xd48627), rgb(0xffdc7b), (h + 0.55) * 5)
      let color = blend(gold, rgb(0xe07b24), (h - 0.24) * 3.6)
      return (ring(r * flute(a), h, a), color * (0.96 + 0.04 * cos(14 * a)))
    }
    // The lower edge of the caramel follows the taper of the custard.
    sauce.rings(192, rows: 18) { i, a in
      var drip: Float = 0
      for (angle, length, width): (Float, Float, Float) in [
        (-0.56, 0.52, 116), (0.13, 0.17, 160), (0.79, 0.69, 95), (1.68, 0.27, 132),
        (2.8, 0.53, 110), (3.56, 0.26, 95), (4.64, 0.64, 98), (5.11, 0.16, 90),
      ] {
        drip += length * exp((cos(a - angle) - 1) * width)
      }
      let edge = 0.377 + 0.018 * cos(a * 9) - drip
      let h = edge + (0.457 - edge) * min(1, Float(i) / 5)
      let radius = 1.043 + (0.56 - h) * 0.276
      let r: Float
      let y: Float
      switch i {
      case 0:
        r = radius - 0.03
        y = edge + 0.005
      case 1...5:
        r = radius + (i == 1 ? 0.042 : 0.022)
        y = i == 1 ? edge + 0.008 : h
      case 6:
        r = 1.068
        y = 0.51
      case 7:
        r = 1.018
        y = 0.544
      case 8:
        r = 0.955
        y = 0.559
      default:
        r = max(0.001, Float(17 - i) * 0.106)
        y = 0.56
      }
      let amber = blend(rgb(0xc8510b), rgb(0xff9e36), min(1, drip + 0.5))
      let caramel = blend(amber, rgb(0x782505), Float(i) / 7)
      return (ring(r * (1 + (flute(a) - 1) * min(1, r * r)), y, a), caramel)
    }
    return [custard, sauce]
  }
}

extension Footing {
  fileprivate static func bubbles() -> [Skin] {
    var base = Skin(.cream)
    var bubbles = Skin(.film)
    var light = Skin(.glint)
    // A pearly centre gives the semi-transparent outer bubbles depth.
    base.rings(64, rows: 17) { i, a in
      let v = (Float(i) / 16 - 0.5) * 3.14
      let r = cos(v) * (1.19 + 0.074 * sin(8 * a))
      return (ring(r, 0.48 * sin(v) - 0.03, a), rgb(0x97ddef))
    }
    func bubble(_ p: Point, _ size: Float) {
      bubbles.bead(
        p, Point(repeating: size), rgb(0x8edfff), sides: size > 0.20 ? 18 : 10, iridescent: true)
      let glimmer = p + Point(-0.36, 0.75, 0.552) * size
      light.bead(glimmer, Point(0.164, 0.078, 0.1) * size, rgb(0xffffff), sides: 8)
      light.bead(
        p + Point(-0.59, 0.57, 0.568) * size, Point(repeating: 0.059 * size), rgb(0xfffdff),
        sides: 6)
    }
    for i in 0..<25 {
      let a = Float(i) * 2.39996
      let r = sqrt(Float(i) / 24) * 1.19
      let size = 0.244 + 0.085 * cos(7 * a)
      let height = 0.56 - size - 0.07 * r * r
      bubble(ring(r, height, a), size)
    }
    for i in 0..<23 {
      let a = Float(i) * 2 * .pi / 23
      let size = 0.155 + 0.146 * abs(sin(a * 4.5))
      bubble(ring(1.24 + 0.05 * sin(3 * a), -0.16 + 0.056 * sin(7 * a), a), size)
      bubble(
        ring(1.29 + 0.105 * cos(5 * a), 0.16 + 0.14 * cos(7 * a), a + 0.12),
        0.085 + 0.052 * cos(9 * a))
    }
    return [base, bubbles, light]
  }

  fileprivate static func gummy(_ tint: Point, flowing: Bool) -> [Skin] {
    var outer = Skin(flowing ? .syrup : .gel)
    var inside = Skin(.film)
    var light = Skin(.glint)
    let profile: [(Float, Float)] = [
      (0.002, -0.56), (1.12, -0.56), (1.23, -0.54), (1.28, -0.49), (1.30, -0.4),
      (1.29, -0.23), (1.24, 0.16), (1.2, 0.33), (1.15, 0.44), (1.06, 0.515),
      (0.94, 0.55), (0.79, 0.557), (0.63, 0.56), (0.48, 0.56), (0.32, 0.56),
      (0.16, 0.56), (0.001, 0.56),
    ]
    outer.rings(96, rows: profile.count) { i, a in
      let (r, h) = profile[i]
      let ripple =
        flowing ? 0.078 * sin(5 * a + h * 1.7) + 0.036 * cos(3 * a - h) : 0.049 * sin(9 * a)
      let shade = blend(tint * 0.52, tint, (h + 0.55) * 2)
      let surface = blend(shade, Point(repeating: 1), (h + 0.07) * 0.29)
      return (ring(r * (1 + ripple), h, a), surface)
    }
    for j in 0..<(flowing ? 32 : 54) {
      let a = Float(j) * 2.39996
      let radius: Float = 0.016 + (flowing ? 0.046 : 0.077) * pow(abs(sin(8 * a)), 3)
      let h = -0.32 + 0.55 * abs(sin(3 * a))
      let center = ring(0.29 + 0.745 * abs(sin(7 * a)), h + 0.077 * cos(a * 5), a)
      if !flowing {
        inside.bead(center, Point(repeating: radius), blend(tint, rgb(0xe3fffc), 0.71), sides: 12)
        light.bead(
          center + Point(-0.2, 0.65, 0.7) * radius, Point(repeating: radius * 0.38), rgb(0xffffff),
          sides: 6)
      } else {
        let r = 1.042 * (1 + 0.078 * sin(5 * a + 0.9) + 0.036 * cos(3 * a - 0.51))
        light.bead(
          ring(r, 0.52, a), Point(radius, 0.023, 0.03), rgb([0xffbbce, 0xfff49b, 0xfef5ff][j % 3]),
          sides: 8)
      }
    }
    return flowing ? [outer, light] : [inside, light, outer]
  }

  fileprivate static func bonbon(cracked: Bool) -> [Skin] {
    var center = Skin(.syrup)
    var shell = Skin(.wax)
    let profile: [(Float, Float)] = [
      (0.002, -0.56), (1.08, -0.56), (1.24, -0.52), (1.32, -0.4), (1.345, -0.24),
      (1.34, 0.18), (1.32, 0.33), (1.27, 0.43), (1.15, 0.499), (0.98, 0.535),
      (0.82, 0.55), (0.64, 0.555), (0.46, 0.559), (0.28, 0.56), (0.14, 0.56), (0.001, 0.56),
    ]
    center.rings(80, rows: profile.count) { i, a in
      let (r, h) = profile[i]
      let color = blend(rgb(0xb40d4c), rgb(0xff639f), h + 0.51)
      return (ring(r, h, a), color)
    }
    // An irregular fracture line leaves a raised lip when the cap breaks.
    shell.rings(112, rows: 10) { i, a in
      let fracture = 0.97 + 0.066 * sin(11 * a) + 0.042 * cos(24 * a) + 0.04 * sin(33 * a)
      let end = cracked ? fracture : 0.002
      let edge = 0.58 - 0.065 * (fracture - 0.96)
      let rows: [(Float, Float)] = [
        (1.27, 0.01), (1.355, 0.08 + 0.053 * sin(6 * a)), (1.375, 0.21),
        (1.36, 0.35), (1.31, 0.465), (1.2, 0.552), (1.14, 0.56),
        (cracked ? fracture + 0.012 : 0.88, cracked ? edge : 0.582),
        (end, cracked ? edge - 0.02 : 0.586), (end, cracked ? 0.445 : 0.545),
      ]
      let (r, h) = rows[i]
      let color = blend(rgb(0xf3ad72), rgb(0xffefba), h * 1.9)
      return (ring(r, h, a), i == 9 ? color * 0.72 : color)
    }
    return [center, shell]
  }

  fileprivate func skins(cracked: Bool) -> [Skin] {
    switch self {
    case .macaron(let c): return Self.macaron(rgb(c))
    case .wax: return Self.bonbon(cracked: cracked)
    case .pudding: return Self.flan()
    case .foam: return Self.bubbles()
    case .jelly(let c): return Self.gummy(rgb(c), flowing: false)
    case .slime(let c): return Self.gummy(rgb(c), flowing: true)
    }
  }
}

// Matte shells scatter the key light. The syrup and film also pick up the
// long reflections of a softbox and skylight, especially at grazing angles.
extension Finish {
  fileprivate var gloss: (strength: Float, sharpness: Float, reflection: Float, opacity: Float) {
    switch self {
    case .mallow: return (0.16, 0.23, 0.055, 1)
    case .berry: return (0.28, 0.32, 0.13, 1)
    case .icing: return (0.115, 0.22, 0.045, 1)
    case .crumb: return (0.02, 0.1, 0, 1)
    case .biscuit: return (0.06, 0.15, 0, 1)
    case .cream: return (0.055, 0.22, 0, 1)
    case .custard: return (0.16, 0.31, 0.12, 1)
    case .caramel: return (0.78, 0.54, 0.51, 0.78)
    case .wax: return (0.13, 0.38, 0.14, 1)
    case .syrup: return (0.46, 0.51, 0.38, 1)
    case .gel: return (0.74, 0.65, 0.62, 0.55)
    case .film: return (0.85, 0.72, 0.75, 0.68)
    case .glint: return (0.26, 0.3, 0, 1)
    }
  }
}

func softbox(_ u: Float, _ v: Float) -> Point {
  let x = abs(u - 0.5)
  let y = abs(v - 0.31)
  let pane = max(abs(x - 0.21) * 12, y * 9)
  let light = min(1, max(0, (1 - pane) * 10))
  let ceiling = max(0, 1 - abs(v - 0.12) * 13)
  let rim = max(0, 1 - abs(x - 0.43) * 46) * max(0, 1 - abs(v - 0.45) * 3)
  return Point(0.045, 0.043, 0.068) + Point(repeating: light + rim) + Point(0.64, 0.79, 1) * ceiling
}

#if os(iOS)
  import UIKit

  enum Studio {
    static let reflections = texture(256, 128, softbox)
    static let shadows = (0...8).map { level in
      texture(96, 96) { u, v in
        let x = (u - 0.5) * 4
        let z = (v - 0.5) * 4
        let dark = exp(-3.3 * (x * x + z * z * 1.48)) * Float(level) / 8
        return Point(repeating: 1) - Point(0.44, 0.57, 0.46) * dark
      }
    }

    static func texture(_ width: Int, _ height: Int, _ sample: (Float, Float) -> Point) -> UIImage {
      var pixels = [UInt8]()
      pixels.reserveCapacity(width * height * 4)
      for y in 0..<height {
        for x in 0..<width {
          let color = sample(Float(x) / Float(width - 1), Float(y) / Float(height - 1))
          for channel in 0..<3 { pixels.append(UInt8(255 * sqrt(min(1, max(0, color[channel]))))) }
          pixels.append(255)
        }
      }
      guard let provider = CGDataProvider(data: Data(pixels) as CFData),
        let image = CGImage(
          width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
          provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
      else { return UIImage() }
      return UIImage(cgImage: image)
    }
  }

  extension Skin {
    func geometry(pressed: Bool) -> SCNGeometry {
      let p = positions(pressed: pressed)
      let n = normals(p)
      let uv = vertices.map { SIMD2<Float>($0.x, $0.z) * 0.25 + SIMD2(repeating: 0.5) }
      let detail = vertices.map { finish.detailUV($0) }
      func source<T>(_ values: [T], _ semantic: SCNGeometrySource.Semantic, _ components: Int)
        -> SCNGeometrySource
      {
        SCNGeometrySource(
          data: values.withUnsafeBytes { Data($0) }, semantic: semantic,
          vectorCount: values.count, usesFloatComponents: true, componentsPerVector: components,
          bytesPerComponent: MemoryLayout<Float>.stride, dataOffset: 0,
          dataStride: MemoryLayout<T>.stride)
      }
      let data = [
        source(p, .vertex, 3), source(n, .normal, 3), source(colors, .color, 4),
        source(uv, .texcoord, 2), source(detail, .texcoord, 2),
      ]
      let element = SCNGeometryElement(indices: triangles, primitiveType: .triangles)
      return SCNGeometry(sources: data, elements: [element])
    }

    func surface() -> SCNMaterial {
      let m = SCNMaterial()
      let gloss = finish.gloss
      m.lightingModel = .blinn
      m.diffuse.contents = UIColor.white
      m.specular.contents = UIColor.white
      m.specular.intensity = CGFloat(gloss.strength)
      m.shininess = CGFloat(gloss.sharpness)
      if gloss.reflection > 0 {
        m.reflective.contents = Studio.reflections
        m.reflective.intensity = CGFloat(gloss.reflection)
        m.fresnelExponent = 1.6
      }
      if gloss.opacity < 1 {
        m.transparency = CGFloat(gloss.opacity)
        m.transparencyMode = finish == .gel ? .dualLayer : .aOne
      }
      if let micro = finish.micro {
        micro.apply(to: m, channel: 1)
      }
      m.multiply.contents = Studio.shadows[0]
      return m
    }
  }

  // All copies share the immutable geometry buffers. Only the occupied step needs
  // a morpher. Its materials are independent so the shadow can follow the jump.
  final class FootingLibrary {
    private struct Layer {
      let base: SCNGeometry
      let pressed: SCNGeometry
    }
    private var cache = [Footing: [Layer]]()
    private var crackedWax: [Layer]?

    func model(_ style: Footing, occupied: Bool, cracked: Bool = false) -> SCNNode {
      let root = SCNNode()
      let broken = style == .wax && cracked
      let layers: [Layer]
      if let prior = broken ? crackedWax : cache[style] {
        layers = prior
      } else {
        layers = style.skins(cracked: broken).map { skin in
          let base = skin.geometry(pressed: false)
          base.materials = [skin.surface()]
          return Layer(base: base, pressed: skin.geometry(pressed: true))
        }
        if broken { crackedWax = layers } else { cache[style] = layers }
      }
      for layer in layers {
        let node = SCNNode(geometry: layer.base)
        if layer.base.firstMaterial?.transparencyMode == .dualLayer {
          node.renderingOrder = 4
        } else if (layer.base.firstMaterial?.transparency ?? 1) < 1 {
          node.renderingOrder = 2
        }
        if occupied {
          node.geometry = layer.base.copy() as? SCNGeometry
          node.geometry?.materials = layer.base.materials.compactMap { $0.copy() as? SCNMaterial }
          let morph = SCNMorpher()
          morph.targets = [layer.pressed]
          node.morpher = morph
        }
        root.addChildNode(node)
      }
      return root
    }

    func deform(_ node: SCNNode, pressure: Float, shadow: Float, height: Float = 0) {
      let light = Studio.shadows[Int((min(1, max(0, shadow)) * 8).rounded())]
      for layer in node.childNodes {
        layer.morpher?.setWeight(CGFloat(max(0, pressure)), forTargetAt: 0)
        if let multiply = layer.geometry?.firstMaterial?.multiply,
          multiply.contents as? UIImage !== light
        {
          multiply.contents = light
        }
      }
      // The rebound lifts the centre past its resting height. Anchor the base.
      let rebound = max(0, -pressure)
      node.simdScale = Point(1 - 0.13 * rebound, 1 + 0.55 * rebound, 1 - 0.13 * rebound)
      node.position.y = height - 0.56 + 0.31 * rebound
    }
  }
#endif
