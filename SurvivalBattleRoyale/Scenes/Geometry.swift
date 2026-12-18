import SceneKit
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

enum Geometry {
    static let ink = UIColor(hex: 0x111e27)
    static let steel = UIColor(hex: 0x465b62)
    static let brass = UIColor(hex: 0xe8ac5f)
    static let mint = UIColor(hex: 0x79dfce)

    static func material(_ color: UIColor, glow: Bool = false) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = glow ? .constant : .lambert
        return material
    }

    static func paint(_ geometry: SCNGeometry, _ color: UIColor, glow: Bool = false) -> SCNNode {
        geometry.firstMaterial = material(color, glow: glow)
        return SCNNode(geometry: geometry)
    }

    static func box(_ w: Float, _ h: Float, _ d: Float, _ color: UIColor,
                    at position: SCNVector3 = SCNVector3Zero, bevel: Float = 0, glow: Bool = false) -> SCNNode {
        let geometry = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: CGFloat(bevel))
        let node = paint(geometry, color, glow: glow)
        node.position = position
        return node
    }

    static func sphere(_ radius: CGFloat, _ color: UIColor, glow: Bool = false) -> SCNNode {
        let geometry = SCNSphere(radius: radius)
        geometry.segmentCount = 10
        return paint(geometry, color, glow: glow)
    }

    static func cylinder(_ radius: Float, _ height: Float, _ color: UIColor, glow: Bool = false) -> SCNNode {
        let geometry = SCNCylinder(radius: CGFloat(radius), height: CGFloat(height))
        geometry.radialSegmentCount = 10
        return paint(geometry, color, glow: glow)
    }

    static func beam(from: SIMD3<Float>, to: SIMD3<Float>, width: Float, color: UIColor) -> SCNNode {
        let offset = to - from
        let length = sqrt(offset.x * offset.x + offset.y * offset.y + offset.z * offset.z)
        let node = box(width, width, max(0.001, length), color, glow: true)
        node.simdPosition = (from + to) / 2
        if length > 0.001 { node.simdLook(at: to) }
        node.castsShadow = false
        return node
    }
}
