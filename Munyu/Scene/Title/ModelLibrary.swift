import SceneKit

// Templates never enter a live scene. SCNNode.clone shares immutable geometry and
// materials, while each instance gets its own animation pivots.
enum ModelLibrary {
  private static let templates = NSCache<NSString, SCNNode>()

  static func load(_ path: String) -> SCNNode {
    if let cached = templates.object(forKey: path as NSString) { return cached.clone() }
    let file = (path as NSString).lastPathComponent
    let folder = "Models/" + (path as NSString).deletingLastPathComponent
    guard let url = Bundle.main.url(forResource: file, withExtension: "usdz", subdirectory: folder)
    else {
      assertionFailure("Missing bundled model \(path)")
      return SCNNode()
    }
    do {
      let scene = try SCNScene(url: url)
      let template = scene.rootNode.clone()
      #if os(iOS)
        template.enumerateChildNodes { node, _ in
          guard let paint = node.geometry?.firstMaterial,
            let name = node.name?.split(separator: "_").last
          else { return }
          switch name {
          case "Armor", "Trim", "Brass", "Honey": SurfaceGrain.steel.apply(to: paint)
          case "Velvet", "fff9ed", "Tint": SurfaceGrain.sugar.apply(to: paint)
          default: break
          }
        }
      #endif
      templates.setObject(template, forKey: path as NSString)
      return template.clone()
    } catch {
      assertionFailure("Could not open \(path): \(error)")
      return SCNNode()
    }
  }
}

extension SCNNode {
  func modelPart(_ name: String) -> SCNNode {
    guard let part = childNode(withName: name, recursively: true) else {
      assertionFailure("Missing model part \(name)")
      return SCNNode()
    }
    return part
  }

  // Runtime changes such as warning lights and flavour tints must be local.
  @discardableResult
  func localPaint() -> SCNMaterial? {
    guard let geometry = geometry?.copy() as? SCNGeometry,
      let paint = geometry.firstMaterial?.copy() as? SCNMaterial
    else { return nil }
    geometry.materials = [paint]
    self.geometry = geometry
    return paint
  }
}
