import SceneKit
import UIKit
import simd

final class BattleEffects {
    private enum Kind: CaseIterable {
        case flash, smoke, dust, flare, casing, tracer, spark, ring, light

        func prototype() -> SCNNode {
            let node: SCNNode
            switch self {
            case .flash, .smoke, .dust, .flare:
                let pane = SCNPlane(width: 1, height: 1)
                let glow = self == .flash || self == .flare
                let tint: UInt32 = glow ? (self == .flash ? 0xffcc82 : 0xffb872) : (self == .smoke ? 0xaab1b4 : 0xa08e75)
                pane.firstMaterial = texture(glow ? "EffectFlash" : "EffectCloud", color: UIColor(hex: tint), additive: glow)
                node = SCNNode(geometry: pane)
                node.renderingOrder = 5
            case .casing:
                let cylinder = SCNCylinder(radius: 0.012, height: 0.044)
                cylinder.radialSegmentCount = 8
                node = Geometry.paint(cylinder, UIColor(hex: 0xa28758))
            case .tracer, .spark:
                node = Geometry.box(1, 1, 1, UIColor(hex: self == .tracer ? 0xffd490 : 0xffbd71), glow: true)
            case .ring:
                let ring = SCNTorus(ringRadius: 0.43, pipeRadius: 0.008)
                ring.ringSegmentCount = 38
                node = Geometry.paint(ring, UIColor(hex: 0xffd48a), glow: true)
            case .light:
                node = SCNNode()
                let lamp = SCNLight()
                lamp.type = .omni
                lamp.color = UIColor(hex: 0xffb768)
                lamp.attenuationStartDistance = 0.12
                lamp.attenuationEndDistance = 3.6
                node.light = lamp
            }
            node.castsShadow = false
            return node
        }
    }

    private struct Particle {
        let kind: Kind
        let node: SCNNode
        let origin: SIMD3<Float>
        let travel: SIMD3<Float>
        let initialSize: Float
        let growth: Float
        let opacity: CGFloat
        let start: Float
        let duration: Float
    }

    private let root: SCNNode
    private var pool: [Kind: [SCNNode]] = [:]
    private var live: [Particle] = []
    private var random = MatchRandom(seed: 81703)
    private var time: Float = 0
    private var busy = false
    private var remoteStarts = 0
    var templates: [SCNNode] { pool.values.compactMap { $0.first } }

    init(parent: SCNNode) {
        root = parent
        live.reserveCapacity(72)
        // Geometry, textures and materials are shared across bursts.
        for kind in Kind.allCases {
            let prototype = kind.prototype()
            let count = kind == .light ? 1 : 5
            pool[kind] = [prototype] + (0..<count).map { _ in prototype.clone() }
        }
    }

    func advance(to now: Float, busy: Bool) {
        time = now
        self.busy = busy
        remoteStarts = 0
        for index in live.indices.reversed() {
            let particle = live[index]
            let node = particle.node
            let t = max(0, (now - particle.start) / particle.duration)
            if t >= 1 {
                node.removeFromParentNode()
                pool[particle.kind]?.append(node)
                live.swapAt(index, live.count - 1)
                live.removeLast()
                continue
            }
            node.opacity = particle.opacity * CGFloat(1 - t * t)
            if particle.kind == .casing {
                node.simdPosition = particle.origin + particle.travel * t + SIMD3(0, -0.86 * t * t, 0)
                node.eulerAngles = SCNVector3(6.6 * t, 4.3 * t, 2 * t)
            } else if particle.travel != .zero {
                node.simdPosition = particle.origin + particle.travel * t
            }
            if particle.growth != 0 {
                node.simdScale = SIMD3(repeating: particle.initialSize + particle.growth * t)
            }
        }
    }

    // Reserve capacity for the local player, nearby impacts and explosions.
    @discardableResult
    private func emit(_ kind: Kind, at origin: SIMD3<Float>, duration: Float, priority: Bool,
                      travel: SIMD3<Float> = .zero, size: Float = 1, endSize: Float? = nil,
                      opacity: CGFloat = 1) -> SCNNode? {
        guard live.count < (busy ? 48 : 72) else { return nil }
        if !priority {
            guard live.count < (busy ? 30 : 55), remoteStarts < (busy ? 9 : 18) else { return nil }
            remoteStarts += 1
        }
        // Keep one detached prototype even when all prewarmed nodes are in use.
        guard let prototype = pool[kind]?.first else { return nil }
        let node = (pool[kind]?.count ?? 0) > 1 ? pool[kind, default: []].removeLast() : prototype.clone()
        node.simdPosition = origin
        node.simdScale = SIMD3(repeating: size)
        node.eulerAngles = SCNVector3Zero
        node.opacity = opacity
        if kind == .flash || kind == .smoke || kind == .dust || kind == .flare {
            if node.constraints?.isEmpty != false { node.constraints = [SCNBillboardConstraint()] }
        }
        live.append(Particle(kind: kind, node: node, origin: origin, travel: travel,
                             initialSize: size, growth: (endSize ?? size) - size,
                             opacity: opacity, start: time, duration: duration))
        root.addChildNode(node)
        return node
    }

    func shot(_ shot: ShotVisual, weapon: WeaponModel?, viewer: Actor, firstPerson: Bool, view: CombatView) {
        let eye = SIMD3(viewer.position.x, viewer.eye, viewer.position.y)
        let distance = simd_distance(shot.origin, eye)
        let local = shot.actor == viewer.id
        let visible = local || view.visible(shot.origin, padding: 2)
        let incoming = shot.traces.contains { simd_distance_squared($0.end, eye) < 100 }
        if shot.weapon.firearm && (visible || incoming) {
            let scope = local && firstPerson && weapon == nil
            let source = weapon?.pointOfFire(relativeTo: nil) ?? shot.origin + shot.direction * 0.57
            let large = shot.weapon == .shotgun || shot.weapon == .sniper
            let scale: Float = large ? 0.53 : shot.weapon == .pistol ? 0.32 : 0.40
            if visible && distance < 110 && !scope {
                let flash = emit(.flash, at: source + shot.direction * 0.07, duration: 0.055, priority: local,
                                 size: scale, endSize: scale * 0.83, opacity: local && firstPerson ? 0.71 : 0.94)
                flash?.eulerAngles.z = random.value(-.pi, .pi)
                if local || distance < (busy ? 12 : 37) {
                    let lift = shot.direction * 0.44 + SIMD3<Float>(0.13, 0.23, -0.05)
                    emit(.smoke, at: source + shot.direction * 0.16, duration: busy ? 0.28 : 0.49,
                         priority: local, travel: lift, size: scale, endSize: scale * 2.65, opacity: 0.32)
                    if let weapon, local || !busy {
                        let kick = SIMD3(-shot.direction.z, 0.53, shot.direction.x)
                        emit(.casing, at: weapon.casingOrigin(), duration: 0.51, priority: local, travel: kick)
                    }
                    if local && !firstPerson && !busy {
                        emit(.light, at: source, duration: 0.049, priority: true)?.light?.intensity = large ? 380 : 245
                    }
                }
            }
            if let trace = shot.traces.first, local || incoming || !busy || distance < 45 {
                let displacement = trace.end - source
                let length = simd_length(displacement)
                if length > 0.75 {
                    let direction = displacement / length
                    let offset = direction * min(0.77, length * 0.38)
                    let segment = direction * min(shot.weapon == .sniper ? 3.2 : 1.75, length * 0.45)
                    beam(.tracer, from: source + offset, segment: segment, travel: displacement - offset - segment,
                         width: shot.weapon == .sniper ? 0.026 : 0.019, duration: min(0.095, 0.035 + length / 1750),
                         priority: local || incoming)
                }
            }
        }
        for trace in shot.traces where trace.contact != .air {
            let range = simd_distance(trace.end, eye)
            guard range < 108, local || range < 10 || view.visible(trace.end, padding: 1) else { continue }
            let center = trace.end - shot.direction * 0.025
            let size: Float = center.y < 0.16 ? 0.38 : 0.24
            emit(trace.contact == .actor ? .smoke : .dust, at: center, duration: busy ? 0.24 : 0.4,
                 priority: local || range < 10, travel: -shot.direction * 0.19 + SIMD3(0, 0.29, 0),
                 size: size, endSize: size * 2.1, opacity: trace.contact == .actor ? 0.43 : 0.64)
            if range < 36 && center.y >= 0.16 && trace.contact == .surface && (!busy || local) {
                for _ in 0..<(busy ? 1 : 4) {
                    let offset = -shot.direction * random.value(0.24, 0.56)
                        + SIMD3(random.value(-0.23, 0.23), random.value(-0.05, 0.38), random.value(-0.23, 0.23))
                    beam(.spark, from: center, segment: offset * 0.21, travel: offset, width: 0.012,
                         duration: 0.19, priority: false)
                }
            }
            if busy && !local { break }
        }
    }

    private func beam(_ kind: Kind, from start: SIMD3<Float>, segment: SIMD3<Float>,
                      travel: SIMD3<Float>, width: Float, duration: Float, priority: Bool) {
        let length = simd_length(segment)
        guard length > 0.001,
              let node = emit(kind, at: start + segment / 2, duration: duration, priority: priority,
                              travel: travel, opacity: kind == .tracer ? 0.65 : 1) else { return }
        node.simdOrientation = simd_quatf(from: SIMD3(0, 0, -1), to: segment / length)
        node.simdScale = SIMD3(width, width, length)
    }

    func explosion(at point: Point) {
        let center = SIMD3(point.x, Float(0.31), point.y)
        emit(.flare, at: center + SIMD3(0, 0.47, 0), duration: 0.28, priority: true, size: 1.55, endSize: 5.1)
        emit(.ring, at: center - SIMD3(0, 0.23, 0), duration: 0.37, priority: true, endSize: 12, opacity: 0.57)
        for i in 0..<(busy ? 2 : 4) {
            let angle = Float(i) * .pi / (busy ? 1 : 2) + random.value(-0.15, 0.15)
            let along = SIMD3<Float>(cos(angle), 0, sin(angle))
            emit(.dust, at: center + along * 0.40, duration: 0.89, priority: false,
                 travel: along * 1.7 + SIMD3(0, 0.66, 0), size: 1.08, endSize: 4.2, opacity: 0.68)
        }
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
