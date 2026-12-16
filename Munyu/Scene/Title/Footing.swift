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

enum Finish: String {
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
  fileprivate func skins(cracked: Bool) -> [Skin] {
    let name: String
    var flavor: Point?
    switch self {
    case .macaron(let color):
      name = "Macaron"
      flavor = rgb(color)
    case .jelly(let color):
      name = "Jelly"
      flavor = rgb(color)
    case .slime(let color):
      name = "Slime"
      flavor = rgb(color)
    case .wax: name = cracked ? "WaxCracked" : "Wax"
    case .pudding: name = "Pudding"
    case .foam: name = "Foam"
    }
    let model = ModelLibrary.load("Platforms/" + name)
    var layers = [Skin]()
    model.enumerateChildNodes { node, _ in
      guard let geometry = node.geometry else { return }
      guard let key = node.name?.split(separator: "_").last,
        let finish = Finish(rawValue: String(key)),
        var layer = Skin(finish, geometry: geometry)
      else {
        assertionFailure("Unexpected surface on " + name)
        return
      }
      let paint = geometry.firstMaterial?.diffuse.contents
      #if os(iOS)
        let color = (paint as? UIColor)?.cgColor
      #else
        let color = (paint as? NSColor)?.cgColor
      #endif
      let space = CGColorSpace(name: CGColorSpace.linearSRGB)!
      let components = color?.converted(to: space, intent: .defaultIntent, options: nil)?.components
      let base = components.map { Point(Float($0[0]), Float($0[1]), Float($0[2])) }
        ?? Point(repeating: 1)
      let tint = flavor ?? base
      layer.colors = layer.vertices.map { p in
        let h = p.y
        let shade: Point
        switch finish {
        case .biscuit:
          let rim = blend(tint, rgb(0xae4238), 0.34)
          shade = blend(blend(rim, tint, (abs(h) - 0.18) * 8), rgb(0xfff5df), (h - 0.37) * 0.55)
        case .custard:
          let gold = blend(rgb(0xd48627), base, (h + 0.55) * 5)
          shade = blend(gold, rgb(0xe07b24), (h - 0.24) * 3.6)
        case .caramel:
          shade = blend(rgb(0xed7819), base, h * 2)
        case .wax:
          shade = blend(rgb(0xf3ad72), base, h * 1.9)
        case .syrup, .gel:
          let body = blend(tint * 0.52, tint, (h + 0.55) * 2)
          shade = blend(body, Point(repeating: 1), (h + 0.07) * 0.29)
        case .film:
          shade = flavor.map { blend($0, base, 0.71) } ?? base
        default: shade = base
        }
        return SIMD4(shade, 1)
      }
      layers.append(layer)
    }
    return layers
  }
}

extension Skin {
  // Imported buffers can be interleaved. Preserve vertex order so both morph
  // targets have identical indices, including the edges of the broken wax cap.
  init?(_ finish: Finish, geometry: SCNGeometry) {
    guard let source = geometry.sources(for: .vertex).first,
      source.usesFloatComponents, source.bytesPerComponent == 4, source.componentsPerVector >= 3
    else { return nil }
    self.init(finish)
    vertices = source.data.withUnsafeBytes { bytes in
      (0..<source.vectorCount).map { index in
        let offset = source.dataOffset + index * source.dataStride
        return Point(
          bytes.loadUnaligned(fromByteOffset: offset, as: Float.self),
          bytes.loadUnaligned(fromByteOffset: offset + 4, as: Float.self),
          bytes.loadUnaligned(fromByteOffset: offset + 8, as: Float.self))
      }
    }
    for element in geometry.elements {
      guard element.primitiveType == .triangles, [1, 2, 4].contains(element.bytesPerIndex)
      else { return nil }
      element.data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
        for i in 0..<(element.primitiveCount * 3) {
          switch element.bytesPerIndex {
          case 1: triangles.append(UInt32(bytes[i]))
          case 2: triangles.append(UInt32(bytes.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self)))
          default: triangles.append(bytes.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))
          }
        }
      }
    }
    guard !triangles.isEmpty, triangles.allSatisfy({ $0 < vertices.count }) else { return nil }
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
