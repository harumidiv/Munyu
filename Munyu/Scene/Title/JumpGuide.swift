import SceneKit

/// Where a jump would lead if the button were released now.
struct Flight {
  /// The rider's feet, at even intervals of time.
  var points = [SIMD3<Float>]()
  /// Nil when the jump ends in the sea.
  var landing: (surface: Int, point: SIMD3<Float>)?
  static let interval: Float = 0.06
}

/// A dotted line along a flight, with a ring where it comes down.
final class JumpGuide {
  let node = SCNNode()
  private let ring = SCNNode()
  private var dots = [SCNNode]()
  private let paint = SCNMaterial()
  private static let safe = tint(0xffffff), lost = tint(0xff4b3a)

  init() {
    paint.lightingModel = .constant
    let bead = SCNSphere(radius: 0.085)
    bead.segmentCount = 12
    bead.firstMaterial = paint
    // Only the far side of a larger bead is drawn, which leaves a dark rim.
    let rim = SCNSphere(radius: 0.12)
    rim.segmentCount = 12
    rim.firstMaterial?.lightingModel = .constant
    rim.firstMaterial?.diffuse.contents = tint(0x5a3d7a)
    rim.firstMaterial?.cullMode = .front
    for _ in 0..<40 {
      let dot = SCNNode(geometry: bead)
      dot.castsShadow = false
      let edge = SCNNode(geometry: rim)
      edge.castsShadow = false
      dot.addChildNode(edge)
      node.addChildNode(dot)
      dots.append(dot)
    }
    let edge = SCNTorus(ringRadius: 0.5, pipeRadius: 0.055)
    let disc = SCNCylinder(radius: 0.5, height: 0.01)
    for (shape, alpha) in [(edge as SCNGeometry, 1.0), (disc, 0.38)] {
      let glow = SCNMaterial()
      glow.lightingModel = .constant
      glow.diffuse.contents = tint(0xff3f86).withAlphaComponent(alpha)
      shape.materials = [glow]
      let part = SCNNode(geometry: shape)
      part.castsShadow = false
      ring.addChildNode(part)
    }
    node.addChildNode(ring)
    node.isHidden = true
  }

  func hide() { node.isHidden = true }

  func show(_ flight: Flight, time: Float) {
    node.isHidden = false
    paint.diffuse.contents = flight.landing == nil ? Self.lost : Self.safe
    // The dots run along the line, in the direction of the jump.
    let shift = (time * 1.6).truncatingRemainder(dividingBy: 1)
    for (i, dot) in dots.enumerated() {
      // The first ones would be inside the rider.
      let next = i + 3
      dot.isHidden = next >= flight.points.count
      guard !dot.isHidden else { continue }
      let from = flight.points[next - 1], to = flight.points[next]
      dot.simdPosition = from + (to - from) * shift + SIMD3(0, 0.2, 0)
    }
    ring.isHidden = flight.landing == nil
    if let landing = flight.landing {
      ring.simdPosition = landing.point + SIMD3(0, 0.05, 0)
      ring.simdScale = .init(repeating: 1 + 0.07 * sin(time * 7))
    }
  }
}
