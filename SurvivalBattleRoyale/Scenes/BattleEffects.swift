import SceneKit
import UIKit
import simd

final class BattleEffects {
    private let root: SCNNode
    private var live: [SCNNode] = []
    private var random = MatchRandom(seed: 81703)
    private let glow = texture("EffectFlash", color: UIColor(hex: 0xffcc82), additive: true)
    private let vapor = texture("EffectCloud", color: UIColor(hex: 0xaab1b4), additive: false)
    private let dirt = texture("EffectCloud", color: UIColor(hex: 0xa08e75), additive: false)
    private let flare = texture("EffectFlash", color: UIColor(hex: 0xffb872), additive: true)
    private let shell: SCNGeometry = {
        let cylinder = SCNCylinder(radius: 0.012, height: 0.044)
        cylinder.radialSegmentCount = 8
        cylinder.firstMaterial = Geometry.material(UIColor(hex: 0xa28758))
        return cylinder
    }()

    init(parent: SCNNode) { root = parent }

    func shot(_ shot: ShotVisual, weapon: WeaponModel?, viewer: Actor, firstPerson: Bool) {
        let distance = simd_distance(shot.origin, SIMD3(viewer.position.x, viewer.eye, viewer.position.y))
        let isLocal = shot.actor == viewer.id
        if shot.weapon.firearm {
            let near = distance < 37
            let muzzle = weapon?.pointOfFire(relativeTo: nil) ?? shot.origin + shot.direction * 0.46
            let source = isLocal && firstPerson && weapon == nil ? shot.origin + shot.direction * 0.57 : muzzle
            let scale: Float = shot.weapon == .shotgun || shot.weapon == .sniper ? 0.53 : shot.weapon == .pistol ? 0.32 : 0.40
            if distance < 110 && !(isLocal && firstPerson && weapon == nil) {
                let image = billboard(glow, width: scale, at: source + shot.direction * 0.07)
                image.opacity = isLocal && firstPerson ? 0.71 : 0.94
                image.eulerAngles.z = random.value(-.pi, .pi)
                add(image, duration: 0.055, motion: .scale(to: 0.83, duration: 0.055))
            }
            if near && !(isLocal && firstPerson && weapon == nil) {
                let smoke = billboard(vapor, width: scale * 0.98, at: source + shot.direction * 0.16)
                smoke.opacity = 0.32
                let lift = shot.direction * 0.44 + SIMD3<Float>(0.13, 0.23, -0.05)
                add(smoke, duration: 0.49, motion: .group([
                    move(lift, duration: 0.49), .scale(to: 2.65, duration: 0.49)
                ]))
                if let weapon { casing(at: weapon.casingOrigin(), forward: shot.direction) }
                if isLocal && !firstPerson { localLight(at: source, larger: shot.weapon == .shotgun) }
            }

            if let trace = shot.traces.first {
                tracer(from: source, to: trace.end, long: shot.weapon == .sniper)
            }
        }
        for trace in shot.traces where trace.contact != .air {
            let sight = SIMD3(viewer.position.x, viewer.eye, viewer.position.y)
            if simd_distance(trace.end, sight) > 108 { continue }
            impact(trace, from: shot.direction, near: simd_distance(trace.end, sight) < 36)
        }
    }

    func explosion(at point: Point) {
        let center = SIMD3(point.x, Float(0.31), point.y)
        let light = billboard(flare, width: 1.55, at: center + SIMD3(0, 0.47, 0))
        add(light, duration: 0.28, motion: .scale(to: 3.3, duration: 0.28))
        let ringGeometry = SCNTorus(ringRadius: 0.43, pipeRadius: 0.008)
        ringGeometry.ringSegmentCount = 38
        let ring = Geometry.paint(ringGeometry, UIColor(hex: 0xffd48a), glow: true)
        ring.simdPosition = center - SIMD3(0, 0.23, 0)
        ring.opacity = 0.57
        add(ring, duration: 0.37, motion: .scale(to: 12.0, duration: 0.37))
        for i in 0..<4 {
            let angle = Float(i) * .pi / 2 + random.value(-0.15, 0.15)
            let along = SIMD3<Float>(cos(angle), 0, sin(angle))
            let cloud = billboard(dirt, width: 1.08, at: center + along * 0.40)
            cloud.opacity = 0.68
            add(cloud, duration: 0.89, motion: .group([
                move(along * 1.7 + SIMD3(0, 0.66, 0), duration: 0.89), .scale(to: 3.9, duration: 0.89)
            ]))
        }
    }

    private func tracer(from start: SIMD3<Float>, to end: SIMD3<Float>, long: Bool) {
        let displacement = end - start
        let distance = simd_length(displacement)
        guard distance > 0.75 else { return }
        let direction = displacement / distance
        let offset = direction * min(0.77, distance * 0.38)
        let segment = direction * min(long ? 3.2 : 1.75, distance * 0.45)
        let node = Geometry.beam(from: start + offset, to: start + offset + segment, width: long ? 0.026 : 0.019,
                                 color: UIColor(hex: 0xffd490))
        node.opacity = 0.65
        let duration = Double(min(0.095, 0.035 + distance / 1750))
        add(node, duration: duration, motion: move(displacement - offset - segment, duration: duration))
    }

    private func impact(_ trace: ShotTrace, from direction: SIMD3<Float>, near: Bool) {
        let center = trace.end - direction * 0.025
        let ground = center.y < 0.16
        let cloud = billboard(trace.contact == .actor ? vapor : dirt, width: ground ? 0.38 : 0.24, at: center)
        cloud.opacity = trace.contact == .actor ? 0.43 : 0.64
        add(cloud, duration: 0.40, motion: .group([
            move(-direction * 0.19 + SIMD3(0, 0.29, 0), duration: 0.40), .scale(to: 2.1, duration: 0.40)
        ]))
        if near && !ground && trace.contact == .surface {
            for _ in 0..<4 {
                let offset = -direction * random.value(0.24, 0.56)
                    + SIMD3(random.value(-0.23, 0.23), random.value(-0.05, 0.38), random.value(-0.23, 0.23))
                let spark = Geometry.beam(from: center, to: center + offset * 0.21, width: 0.012,
                                          color: UIColor(hex: 0xffbd71))
                add(spark, duration: 0.19, motion: move(offset, duration: 0.19))
            }
        }
    }

    private func casing(at origin: SIMD3<Float>, forward: SIMD3<Float>) {
        let node = SCNNode(geometry: shell)
        node.simdPosition = origin
        let kick = SIMD3(-forward.z * 0.47, 0.24, forward.x * 0.47)
        let arc = SCNAction.sequence([
            move(kick, duration: 0.125),
            move(kick * 1.18 - SIMD3(0, 0.57, 0), duration: 0.38)
        ])
        add(node, duration: 0.51, motion: .group([
            arc, .rotateBy(x: 6.6, y: 4.3, z: 2.0, duration: 0.51)
        ]))
    }

    private func localLight(at origin: SIMD3<Float>, larger: Bool) {
        let node = SCNNode()
        node.simdPosition = origin
        let light = SCNLight()
        light.type = .omni
        light.intensity = larger ? 380 : 245
        light.color = UIColor(hex: 0xffb768)
        light.attenuationStartDistance = 0.12
        light.attenuationEndDistance = 3.6
        node.light = light
        add(node, duration: 0.049)
    }

    private func billboard(_ material: SCNMaterial, width: Float, at position: SIMD3<Float>) -> SCNNode {
        let plane = SCNPlane(width: CGFloat(width), height: CGFloat(width))
        plane.firstMaterial = material
        let node = SCNNode(geometry: plane)
        node.simdPosition = position
        node.constraints = [SCNBillboardConstraint()]
        // Transparent effects sort after the scene and retain depth tests against cover.
        node.renderingOrder = 5
        return node
    }

    private func add(_ node: SCNNode, duration: TimeInterval, motion: SCNAction? = nil) {
        live.removeAll { $0.parent == nil }
        if live.count >= 72 { live.removeFirst().removeFromParentNode() }
        node.castsShadow = false
        root.addChildNode(node)
        live.append(node)
        let fade = SCNAction.fadeOut(duration: duration)
        fade.timingMode = .easeIn
        let animation = motion.map { SCNAction.group([fade, $0]) } ?? fade
        node.runAction(.sequence([animation, .removeFromParentNode()]))
    }

    private func move(_ offset: SIMD3<Float>, duration: TimeInterval) -> SCNAction {
        .moveBy(x: CGFloat(offset.x), y: CGFloat(offset.y), z: CGFloat(offset.z), duration: duration)
    }
}

private func texture(_ image: String, color: UIColor, additive: Bool) -> SCNMaterial {
    let material = SCNMaterial()
    material.lightingModel = .constant
    material.diffuse.contents = color
    material.transparent.contents = UIImage(named: image) ?? UIColor.white
    material.transparencyMode = .aOne
    material.blendMode = additive ? .add : .alpha
    material.writesToDepthBuffer = false
    material.isDoubleSided = true
    return material
}
