import SceneKit
import UIKit

final class WeaponModel {
    let root: SCNNode
    let weapon: Weapon
    private let magazine: SCNNode
    private let action: SCNNode
    private let muzzle: SCNNode
    private let rear: SCNNode
    private let support: SCNNode
    private let ejection: SCNNode
    private let handRig = SCNNode()
    private var supportHand: SCNNode?

    // Each instance animates its own nodes and shares immutable meshes and finishes.
    private static let library: [Weapon: SCNNode] = Dictionary(uniqueKeysWithValues: Weapon.allCases.map {
        ($0, WeaponArt.compact(WeaponArt.build($0)))
    })

    static var combatTemplates: [SCNNode] { Array(library.values) + Array(distantLibrary.values) }

    private static let distantLibrary: [Weapon: SCNNode] = library.filter { $0.key.firearm }.compactMapValues { template in
        guard let muzzle = template.childNode(withName: "muzzle", recursively: false) else { return nil }
        let mesh = SCNNode()
        let material = Geometry.material(Geometry.steel)
        let length = -muzzle.position.z
        func part(_ x: Float, _ y: Float, _ z: Float, height: Float, depth: Float) {
            let box = SCNBox(width: CGFloat(x), height: CGFloat(y), length: CGFloat(z), chamferRadius: 0)
            box.firstMaterial = material
            let node = SCNNode(geometry: box)
            node.simdPosition = SIMD3(0, height, depth)
            mesh.addChildNode(node)
        }
        let stock: Float = length < 0.5 ? 0.04 : 0.22
        part(0.084, 0.14, length * 0.64 + stock, height: 0.02, depth: stock / 2 - length * 0.32)
        part(0.04, 0.04, length * 0.36, height: muzzle.position.y, depth: -length * 0.82)
        part(0.064, 0.17, 0.1, height: -0.10, depth: -0.08)
        let model = SCNNode()
        let shell = mesh.flattenedClone()
        shell.castsShadow = false
        model.addChildNode(shell)
        for name in ["muzzle", "rear", "support", "ejection"] {
            if let anchor = template.childNode(withName: name, recursively: false) {
                model.addChildNode(anchor.clone())
            }
        }
        return model
    }

    init(_ weapon: Weapon, firstPerson: Bool = false, distant: Bool = false) {
        self.weapon = weapon
        let simple = distant ? Self.distantLibrary[weapon] : nil
        let model = (simple ?? Self.library[weapon])?.clone() ?? SCNNode()
        root = model
        magazine = model.childNode(withName: "magazine", recursively: false) ?? SCNNode()
        action = model.childNode(withName: "action", recursively: false) ?? SCNNode()
        muzzle = model.childNode(withName: "muzzle", recursively: false) ?? SCNNode()
        rear = model.childNode(withName: "rear", recursively: false) ?? SCNNode()
        support = model.childNode(withName: "support", recursively: false) ?? SCNNode()
        ejection = model.childNode(withName: "ejection", recursively: false) ?? SCNNode()
        if firstPerson {
            root.addChildNode(handRig)
            let triggerHand = WeaponArt.glove()
            triggerHand.simdPosition = rear.simdPosition
            triggerHand.eulerAngles.x = 0.47
            handRig.addChildNode(triggerHand)
            if weapon != .grenade && weapon != .melee {
                let hand = WeaponArt.glove()
                hand.eulerAngles.z = 0.70
                supportHand = hand
                handRig.addChildNode(hand)
            }
            root.enumerateChildNodes { node, _ in node.castsShadow = false }
        }
    }

    func pose(_ motion: WeaponMotion) {
        magazine.opacity = motion.magazineVisible ? 1 : 0
        magazine.position = SCNVector3(-0.052 * motion.magazine, -0.42 * motion.magazine, 0.16 * motion.magazine)
        magazine.eulerAngles.z = -0.27 * motion.magazine
        action.position.z = motion.action * (weapon == .shotgun ? 0.105 : 0.071)
        action.position.y = weapon == .grenade ? -0.26 * motion.feed : 0
        if let hand = supportHand {
            hand.simdPosition = grip(isSupport: true, motion: motion, relativeTo: root)
        }
    }

    func pointOfFire(relativeTo node: SCNNode?) -> SIMD3<Float> {
        muzzle.simdConvertPosition(.zero, to: node)
    }

    func casingOrigin() -> SIMD3<Float> {
        ejection.simdWorldPosition
    }

    func grip(isSupport: Bool, motion: WeaponMotion, relativeTo node: SCNNode) -> SIMD3<Float> {
        guard isSupport, motion.support > 0 else {
            return (isSupport ? support : rear).simdConvertPosition(.zero, to: node)
        }
        let from = support.simdPosition
        let target = SIMD3<Float>(-0.072, -0.20 - 0.26 * motion.magazine, -0.11 - 0.17 * motion.feed)
        return root.simdConvertPosition(from + (target - from) * motion.support, to: node)
    }
}

private enum WeaponArt {
    private struct Style {
        let barrel: Float
        let shell: Float
        let shoulder: Float
        let accent: UInt32
    }

    private static let carbon = finish(0x283239, metallic: 0.14, roughness: 0.68)
    private static let dark = finish(0x1a2329, metallic: 0.32, roughness: 0.59)
    private static let alloy = finish(0x68747a, metallic: 0.60, roughness: 0.37)
    private static let worn = finish(0x525f66, metallic: 0.48, roughness: 0.46)
    private static let rubber = finish(0x282b2e, metallic: 0.02, roughness: 0.84)
    private static let recess = finish(0x0b1117, metallic: 0.12, roughness: 0.88)
    private static let glass = finish(0x365a65, metallic: 0.48, roughness: 0.22)
    private static let brass = finish(0xb69964, metallic: 0.66, roughness: 0.49)
    private static let lensFilm: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor(hex: 0x68bfca)
        material.transparency = 0.065
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        return material
    }()

    static func compact(_ model: SCNNode) -> SCNNode {
        let shell = SCNNode()
        for node in model.childNodes where node.name == nil {
            node.removeFromParentNode()
            shell.addChildNode(node)
        }
        if !shell.childNodes.isEmpty { model.addChildNode(shell.flattenedClone()) }

        // Merge each articulated part separately, keeping the points used by hands and effects.
        for name in ["magazine", "action"] {
            guard let child = model.childNode(withName: name, recursively: false),
                  !child.childNodes.isEmpty else { continue }
            let baked = child.flattenedClone()
            baked.name = name
            model.replaceChildNode(child, with: baked)
        }
        return model
    }

    static func build(_ weapon: Weapon) -> SCNNode {
        let model = SCNNode()
        for name in ["magazine", "action", "muzzle", "rear", "support", "ejection"] {
            let node = SCNNode()
            node.name = name
            model.addChildNode(node)
        }
        let action = model.childNode(withName: "action", recursively: false)!
        let magazine = model.childNode(withName: "magazine", recursively: false)!
        func marker(_ name: String, _ x: Float, _ y: Float, _ z: Float) {
            model.childNode(withName: name, recursively: false)?.simdPosition = SIMD3(x, y, z)
        }

        let style: Style
        switch weapon {
        case .rifle: style = Style(barrel: 0.88, shell: 0.58, shoulder: 0.31, accent: 0x6d9987)
        case .sniper: style = Style(barrel: 1.18, shell: 0.72, shoulder: 0.37, accent: 0x828e9e)
        case .smg: style = Style(barrel: 0.60, shell: 0.39, shoulder: 0.17, accent: 0x7f9aa6)
        case .shotgun: style = Style(barrel: 0.98, shell: 0.66, shoulder: 0.33, accent: 0xa37b58)
        case .pistol: style = Style(barrel: 0.34, shell: 0.31, shoulder: 0.04, accent: 0xa88e62)
        case .grenade:
            let orb = SCNSphere(radius: 0.092)
            orb.segmentCount = 24
            action.addChildNode(paint(orb, worn, 0, 0.01, -0.07))
            for idx in 0..<3 {
                let band = SCNTorus(ringRadius: 0.093, pipeRadius: 0.0055)
                band.ringSegmentCount = 26
                band.pipeSegmentCount = 6
                let part = paint(band, idx == 2 ? brass : dark, 0, 0.01, -0.07)
                part.eulerAngles = SCNVector3(Float(idx) * 0.68, 0, Float(idx) * 0.51)
                action.addChildNode(part)
            }
            action.addChildNode(box(0.09, 0.035, 0.085, dark, 0, 0.093, -0.07))
            action.addChildNode(box(0.031, 0.006, 0.030, finish(0xbacb87, metallic: 0.26, roughness: 0.31), 0, 0.113, -0.07))
            marker("rear", 0, -0.048, -0.022)
            marker("muzzle", 0, 0.01, -0.16)
            return model
        case .melee:
            model.addChildNode(tube(0.025, 0.20, rubber, 0, 0, -0.01))
            model.addChildNode(tube(0.030, 0.30, worn, 0, 0, -0.24))
            model.addChildNode(tube(0.036, 0.075, dark, 0, 0, -0.40))
            for z: Float in [0.063, -0.10, -0.30, -0.42] {
                model.addChildNode(tube(0.035, 0.019, brass, 0, 0, z))
            }
            marker("rear", 0, -0.014, -0.015)
            marker("muzzle", 0, 0, -0.44)
            return model
        }
        let coating = finish(style.accent, metallic: 0.26, roughness: 0.47)
        let pistol = weapon == .pistol
        let shoulder = style.shoulder
        let front = style.shell
        let high: Float = pistol ? 0.059 : 0.088
        let width: Float = pistol ? 0.045 : 0.089
        let barrelY: Float = pistol ? 0.028 : 0.046
        let end = -style.barrel
        marker("muzzle", 0, barrelY, end - 0.025)
        marker("rear", 0, -0.112, 0.008)
        marker("support", -0.020, -0.052, pistol ? -0.11 : -front * 0.67)
        marker("ejection", width * 0.65, 0.057, -0.095)

        model.addChildNode(profile([
            (-0.076, -0.055), (front * 0.84, -0.061), (front, -0.022),
            (front, high * 0.48), (front * 0.88, high), (-0.070, high), (-0.116, 0.028)
        ], width: width, material: pistol ? dark : carbon))
        model.addChildNode(profile([(-0.040, -0.036), (0.095, -0.034), (0.053, -0.181),
                                    (-0.031, -0.208), (-0.098, -0.18)], width: width * 0.78, material: rubber))

        action.addChildNode(profile([
            (-0.085, high * 0.46), (pistol ? front : 0.19, high * 0.49),
            (pistol ? front : 0.16, high + 0.018), (-0.070, high + 0.018)
        ], width: width * 0.94, material: worn))
        action.addChildNode(box(width * 1.02, 0.029, 0.058, recess, 0, high + 0.015, -0.095, bevel: 0.007))
        for sign: Float in [-1, 1] {
            let x = sign * (width / 2 + 0.002)
            model.addChildNode(box(0.009, 0.041, front * 0.67, coating, x, -0.006, -front * 0.49))
            for notch in 0..<(pistol ? 5 : 7) {
                let z = -0.045 - Float(notch) * (pistol ? 0.022 : 0.037)
                let vent = box(0.006, 0.018, 0.015, recess, x * 1.086, 0.013, z, bevel: 0.002)
                vent.eulerAngles.x = -0.23
                model.addChildNode(vent)
            }
            for z in [-front * 0.30, -front * 0.76] {
                let stud = tube(0.010, 0.005, alloy, x * 1.16, -0.017, z)
                stud.eulerAngles.y = .pi / 2
                model.addChildNode(stud)
            }
        }

        if !pistol {
            model.addChildNode(profile([
                (-0.082, 0.052), (-shoulder * 0.80, 0.045), (-shoulder, 0.017),
                (-shoulder, -0.082), (-shoulder * 0.68, -0.061), (-0.068, -0.028)
            ], width: width * 0.77, material: rubber))
            model.addChildNode(box(width * 0.85, 0.126, 0.033, worn, 0, -0.008, shoulder))
            model.addChildNode(box(width * 0.80, 0.021, front * 0.95, dark, 0, high + 0.024, -front * 0.48))
            for i in 0..<10 {
                let z = -0.054 - Float(i) * (front * 0.085)
                model.addChildNode(box(width * 0.87, 0.011, 0.019, alloy, 0, high + 0.036, z, bevel: 0.003))
            }
        }

        let extensionLength = style.barrel - front + 0.099
        let radius: Float = weapon == .shotgun ? 0.039 : pistol ? 0.019 : 0.026
        model.addChildNode(tube(radius, extensionLength, alloy, 0, barrelY, end + extensionLength / 2))
        model.addChildNode(tube(radius * 1.20, 0.067, worn, 0, barrelY, end + 0.022))
        model.addChildNode(tube(radius * 0.73, 0.004, recess, 0, barrelY, end - 0.013))
        if !pistol {
            model.addChildNode(tube(radius * 1.36, 0.046, dark, 0, barrelY, -front - 0.045))
        }

        if weapon == .sniper {
            model.addChildNode(box(0.052, 0.037, 0.22, dark, 0, 0.142, -0.23))
            model.addChildNode(tube(0.035, 0.33, dark, 0, 0.197, -0.24))
            for z: Float in [-0.075, -0.42] {
                model.addChildNode(tube(0.052, 0.078, worn, 0, 0.197, z))
                model.addChildNode(tube(0.039, 0.011, glass, 0, 0.197, z + (z < -0.2 ? -0.040 : 0.040)))
            }
            model.addChildNode(box(0.063, 0.026, 0.056, alloy, 0, 0.241, -0.23))
            model.addChildNode(box(0.075, 0.053, 0.17, dark, 0, -0.072, -0.20))
        } else if weapon == .shotgun {
            model.addChildNode(tube(0.026, 0.49, dark, 0, -0.029, -0.52))
            action.addChildNode(box(0.093, 0.091, 0.22, coating, 0, -0.027, -0.53, bevel: 0.017))
            for i in 0..<5 {
                action.addChildNode(box(0.102, 0.059, 0.009, rubber, 0, -0.029, -0.44 - Float(i) * 0.039, bevel: 0.004))
            }
        } else {
            let feedHeight: Float = pistol ? 0.074 : weapon == .smg ? 0.28 : 0.195
            magazine.addChildNode(profile([
                (0.008, -0.060), (0.155, -0.058), (0.193, -0.068 - feedHeight),
                (0.083, -0.066 - feedHeight), (0.045, -0.078 - feedHeight * 0.40)
            ], width: width * 0.75, material: dark))
            magazine.addChildNode(box(width * 0.81, 0.024, 0.111, coating, 0, -0.078 - feedHeight, -0.136))
            for side: Float in [-1, 1] {
                magazine.addChildNode(box(0.006, feedHeight * 0.62, 0.018, worn, width * 0.39 * side,
                                          -0.077 - feedHeight * 0.40, -0.122, bevel: 0.002))
            }
        }
        if let mount = weapon.optic?.mount {
            addSight(to: model, mount: mount, rail: pistol ? 0.086 : 0.128, coating: coating)
        }
        return model
    }

    private static func addSight(to model: SCNNode, mount: WeaponOptic.Mount,
                                 rail: Float, coating: SCNMaterial) {
        let r = mount.radius
        let rim = mount.rim
        let halfWidth = r * mount.aspect
        let y = mount.height
        let z = mount.rearZ - mount.depth / 2
        let base = y - r - rail
        model.addChildNode(box(halfWidth * 1.6, base, mount.depth + rim * 2, dark,
                               0, rail + base / 2, z, bevel: rim * 0.4))

        // Leave the opening physically empty so the live scene is visible at
        // every FOV. All rings are centered on the same local -Z axis.
        func housing(_ inset: Float, _ thickness: Float, _ depth: Float, _ material: SCNMaterial, _ centerZ: Float) {
            let node: SCNNode
            if mount.aspect == 1 {
                let ring = SCNTube(innerRadius: CGFloat(r + inset), outerRadius: CGFloat(r + inset + thickness),
                                   height: CGFloat(depth))
                ring.radialSegmentCount = 48
                node = paint(ring, material, 0, y, centerZ)
                node.eulerAngles.x = .pi / 2
            } else {
                func window(_ margin: Float) -> UIBezierPath {
                    let x = CGFloat(halfWidth + margin)
                    let h = CGFloat(r + margin)
                    let bounds = CGRect(x: -x, y: -h, width: x * 2, height: h * 2)
                    return UIBezierPath(roundedRect: bounds, cornerRadius: h * 0.48)
                }
                let frame = window(inset + thickness)
                frame.append(window(inset).reversing())
                let shape = SCNShape(path: frame, extrusionDepth: CGFloat(depth))
                let bounds = shape.boundingBox
                node = paint(shape, material, 0, y, centerZ - (bounds.min.z + bounds.max.z) / 2)
            }
            model.addChildNode(node)
        }

        housing(0, rim, mount.depth, dark, z)
        housing(rim * 0.2, rim * 0.6, rim * 0.25, worn, mount.rearZ + rim * 0.12)
        housing(rim * 0.92, rim * 0.25, mount.depth * 0.26, coating, z - mount.depth * 0.22)
        let pane = SCNPlane(width: CGFloat(halfWidth * 2), height: CGFloat(r * 2))
        pane.cornerRadius = CGFloat(mount.aspect == 1 ? r : r * 0.48)
        model.addChildNode(paint(pane, lensFilm, 0, y, z))
        for sign: Float in [-1, 1] {
            let x = sign * (halfWidth + rim)
            model.addChildNode(box(rim * 1.9, rim * 2.5, mount.depth * 0.81, rubber, x, y, z))
            model.addChildNode(tube(rim * 0.57, rim * 0.33, alloy, x, y, z + mount.depth * 0.41))
            model.addChildNode(box(rim * 0.82, rim * 0.19, rim * 0.12, recess,
                                   x, y, z + mount.depth * 0.41 + rim * 0.17))
        }
    }

    static func glove() -> SCNNode {
        let glove = SCNNode()
        glove.addChildNode(box(0.084, 0.105, 0.143, rubber, 0, -0.008, 0.039, bevel: 0.028))
        glove.addChildNode(box(0.088, 0.090, 0.298, carbon, 0, -0.053, 0.219, bevel: 0.030))
        glove.addChildNode(box(0.094, 0.092, 0.036, worn, 0, -0.044, 0.128, bevel: 0.014))
        return glove
    }

    private static func finish(_ color: UInt32, metallic: CGFloat, roughness: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(hex: color)
        material.metalness.contents = metallic
        material.roughness.contents = roughness
        material.normal.contents = UIImage(named: metallic > 0.25 ? "WeaponAlloyNormal" : "WeaponGripNormal")
        material.normal.intensity = metallic > 0.25 ? 0.30 : 0.59
        material.normal.wrapS = .repeat
        material.normal.wrapT = .repeat
        material.normal.mipFilter = .linear
        return material
    }

    private static func paint(_ geometry: SCNGeometry, _ material: SCNMaterial,
                              _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
        geometry.firstMaterial = material
        let node = SCNNode(geometry: geometry)
        node.simdPosition = SIMD3(x, y, z)
        return node
    }

    private static func box(_ x: Float, _ y: Float, _ z: Float, _ material: SCNMaterial,
                            _ px: Float, _ py: Float, _ pz: Float, bevel: Float = 0.007) -> SCNNode {
        let limit = min(x, min(y, z)) * 0.42
        let geometry = SCNBox(width: CGFloat(x), height: CGFloat(y), length: CGFloat(z),
                              chamferRadius: CGFloat(min(bevel, limit)))
        geometry.chamferSegmentCount = 2
        return paint(geometry, material, px, py, pz)
    }

    private static func tube(_ radius: Float, _ length: Float, _ material: SCNMaterial,
                             _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
        let geometry = SCNCylinder(radius: CGFloat(radius), height: CGFloat(length))
        geometry.radialSegmentCount = 18
        let node = paint(geometry, material, x, y, z)
        node.eulerAngles.x = .pi / 2
        return node
    }

    private static func profile(_ points: [(Float, Float)], width: Float, material: SCNMaterial) -> SCNNode {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: CGFloat(points[0].0), y: CGFloat(points[0].1)))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: CGFloat(point.0), y: CGFloat(point.1)))
        }
        path.close()
        let geometry = SCNShape(path: path, extrusionDepth: CGFloat(width))
        geometry.chamferRadius = 0.008
        let node = paint(geometry, material, 0, 0, 0)
        node.eulerAngles.y = .pi / 2
        return node
    }
}
