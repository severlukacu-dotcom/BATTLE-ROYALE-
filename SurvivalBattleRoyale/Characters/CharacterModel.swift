import SceneKit
import UIKit
import simd

final class CharacterModel {
    let root = SCNNode()
    private let suit = SCNNode()
    private let gear = SCNNode()
    private let chute = SCNNode()
    private let body: MountedHumanoid?
    private var joints: [HumanoidJoint: SCNNode] { body?.joints ?? [:] }
    private var held = SCNNode()
    private var weapon: Weapon?
    private var shotTime: Float = -10
    private var alternate = false
    private var phase: Float = 0
    private var lastTime: Float?
    private var posture: Float = 0

    init(outfit: Outfit, friendly: Bool) {
        root.addChildNode(suit)
        body = HumanoidMesh.mount(outfit, on: suit)
        let trim = friendly ? Geometry.mint : Geometry.brass
        if let chest = joints[.chest] {
            chest.addChildNode(gear)
            gear.position = SCNVector3(-0.08, 0.077, 0)
            chest.addChildNode(Geometry.box(0.055, 0.015, 0.008, trim,
                                            at: SCNVector3(0, 0.064, 0.271), bevel: 0.003, glow: true))
        } else {
            suit.addChildNode(gear)
            gear.position = SCNVector3(-0.08, 1.34, 0)
            suit.addChildNode(Geometry.box(0.38, 1.48, 0.28, Geometry.steel,
                                          at: SCNVector3(0, 0.84, 0), bevel: 0.12))
        }

        let canopyColor = friendly ? UIColor(hex: 0x347f81) : UIColor(hex: 0xb56747)
        for index in -3...3 {
            let x = Float(index) * 0.55
            let panel = Geometry.box(0.59, 0.14, 1.4, index.isMultiple(of: 2) ? canopyColor : trim,
                                     at: SCNVector3(x, 3.5 - abs(x) * 0.18, 0.03), bevel: 0.065)
            panel.eulerAngles.z = -x * 0.13
            chute.addChildNode(panel)
        }
        for side: Float in [-1, 1] {
            for depth: Float in [-0.48, 0.53] {
                chute.addChildNode(Geometry.beam(from: SIMD3(side * 0.33, 1.28, 0),
                                                 to: SIMD3(side * 1.72, 3.21, depth), width: 0.016, color: trim))
            }
        }
        root.addChildNode(chute)
    }

    func animateShot(at time: Float) {
        if time - shotTime > 0.04 { alternate.toggle() }
        shotTime = time
    }

    func render(_ actor: Actor, time: Float, pitch: Float, hideBody: Bool, distance: Float) {
        root.isHidden = !actor.alive
        guard actor.alive else { return }
        root.position = SCNVector3(actor.position.x, actor.altitude, actor.position.y)
        root.eulerAngles.y = -actor.yaw
        chute.isHidden = !actor.parachute
        suit.isHidden = hideBody
        let delta = min(0.05, max(0, time - (lastTime ?? time)))
        lastTime = time
        guard !hideBody else { return }
        body?.updateDetail(distance: distance)

        if actor.equipped != weapon {
            held.removeFromParentNode()
            held = Self.weaponNode(actor.equipped)
            gear.addChildNode(held)
            weapon = actor.equipped
        }
        gear.isHidden = actor.parachute

        let target: Float = actor.stance == .prone ? 2 : actor.stance == .crouching ? 1 : 0
        posture += (target - posture) * min(1, 13 * delta)
        let prone = max(0, posture - 1)
        let crouch = min(posture, 1) * (1 - prone)
        let moving = actor.moving && !actor.parachute
        if moving {
            phase = (phase + delta * (15 - 5 * crouch - 8 * prone)).truncatingRemainder(dividingBy: 2 * .pi)
        }
        let stride = moving ? sin(phase) : 0
        let jump = actor.altitude > 0 && !actor.parachute
        let breath = sin(time * 2.3 + Float(actor.id)) * 0.009
        suit.eulerAngles.x = actor.parachute ? 0.08 : -prone * 1.52
        suit.position.y = prone * 0.225
        joints[.hips]?.position.y = 0.945 - crouch * 0.32 + (moving ? abs(stride) * 0.041 : breath)
        joints[.hips]?.eulerAngles.y = -0.10 * stride
        joints[.spine]?.eulerAngles.z = -0.035 * stride
        joints[.chest]?.eulerAngles = SCNVector3(-0.11 * (moving ? 1 - prone : 0) - 0.15 * crouch, 0.14 * stride, 0.025 * stride)
        joints[.neck]?.eulerAngles.x = prone * 0.57
        joints[.head]?.eulerAngles.x = -0.12 * crouch + pitch * 0.48
        poseLeg(.thighL, .kneeL, .ankleL, swing: stride, crouch: crouch, prone: prone, jump: jump, canopy: actor.parachute)
        poseLeg(.thighR, .kneeR, .ankleR, swing: -stride, crouch: crouch, prone: prone, jump: jump, canopy: actor.parachute)

        let recoil = max(0, 1 - (time - shotTime) * 8)
        let stats = actor.equipped.stats
        let reload = actor.reload > 0 ? sin(min(1, actor.reload / stats.reload) * .pi) : 0
        let striking = actor.equipped == .melee || actor.equipped == .grenade
        gear.eulerAngles = SCNVector3(pitch - reload * 0.52 + recoil * (striking ? 0.94 : stats.kick * 5.4),
                                      striking && alternate ? -recoil * 0.31 : 0,
                                      reload * 0.41 + stride * 0.035)
        gear.position.z = breath + recoil * (striking ? -0.10 : stats.kick * 1.5)
        let forward = gear.simdConvertVector(SIMD3<Float>(0, 0, -1), to: suit)
        if actor.parachute {
            poseArms(left: SIMD3(-0.32, 1.62, -0.13), right: SIMD3(0.32, 1.62, -0.13),
                     grip: SIMD3(0, 1, -0.27))
        } else {
            let oneHanded = striking || actor.equipped == .pistol
            let right = gear.simdConvertPosition(SIMD3(0.19, -0.17, oneHanded ? -0.29 : -0.18), to: suit)
            var left = gear.simdConvertPosition(SIMD3(0.05, -0.18, oneHanded ? -0.23 : -0.39), to: suit)
            if striking { left = SIMD3(-0.24, 1.09 - 0.26 * crouch, -0.16 + 0.08 * stride) }
            left.y -= reload * 0.14
            poseArms(left: left, right: right, grip: forward)
        }
    }

    func display(_ angle: Float) {
        root.eulerAngles.y = angle
        chute.isHidden = true
        gear.isHidden = true
        joints[.head]?.eulerAngles.y = 0.10
    }

    private func poseLeg(_ hip: HumanoidJoint, _ knee: HumanoidJoint, _ foot: HumanoidJoint,
                         swing: Float, crouch: Float, prone: Float, jump: Bool, canopy: Bool) {
        let thigh = jump || canopy ? 0.55 + swing * 0.12 : swing * (0.60 - 0.32 * prone) + crouch * 0.96
        let shin = jump || canopy ? -0.86 : -0.12 - max(0, -swing) * 0.73 - crouch * 1.58 - prone * 0.21
        joints[hip]?.eulerAngles.x = thigh
        joints[knee]?.eulerAngles.x = shin
        joints[foot]?.eulerAngles.x = crouch * 0.68 - swing * 0.16 + prone * 0.34
    }

    private func poseArms(left: SIMD3<Float>, right: SIMD3<Float>, grip: SIMD3<Float>) {
        solveArm(.shoulderL, .elbowL, .wristL, target: left, grip: grip, side: -1)
        solveArm(.shoulderR, .elbowR, .wristR, target: right, grip: grip, side: 1)
    }

    private func solveArm(_ shoulderID: HumanoidJoint, _ elbowID: HumanoidJoint, _ handID: HumanoidJoint,
                          target: SIMD3<Float>, grip: SIMD3<Float>, side: Float) {
        guard let shoulder = joints[shoulderID], let elbow = joints[elbowID],
              let hand = joints[handID], let parent = shoulder.parent else { return }
        let start = shoulder.simdPosition
        let destination = parent.simdConvertPosition(target, from: suit)
        let upper = elbow.simdPosition
        let lower = hand.simdPosition
        let lengthA = simd_length(upper)
        let lengthB = simd_length(lower)
        let ray = destination - start
        let rawDistance = max(0.001, simd_length(ray))
        let direction = ray / rawDistance
        let reach = min(lengthA + lengthB - 0.002, max(abs(lengthA - lengthB) + 0.005, rawDistance))
        let pole = SIMD3<Float>(side * 0.83, -0.75, 0.28)
        let perpendicular = pole - direction * simd_dot(pole, direction)
        let bend = perpendicular / max(0.001, simd_length(perpendicular))
        let along = (lengthA * lengthA - lengthB * lengthB + reach * reach) / (2 * reach)
        let height = sqrt(max(0, lengthA * lengthA - along * along))
        let first = direction * along + bend * height
        let second = direction * reach - first

        let upperRotation = simd_quatf(from: simd_normalize(upper), to: simd_normalize(first))
        let lowerRotation = simd_quatf(from: simd_normalize(lower),
                                       to: upperRotation.inverse.act(simd_normalize(second)))
        shoulder.simdOrientation = upperRotation
        elbow.simdOrientation = lowerRotation
        let handDirection = parent.simdConvertVector(grip, from: suit)
        hand.simdOrientation = simd_quatf(from: SIMD3(0, -1, 0),
                                         to: (upperRotation * lowerRotation).inverse.act(simd_normalize(handDirection)))
    }

    static func weaponNode(_ newValue: Weapon) -> SCNNode {
        let model = SCNNode()
        let accent = Geometry.brass
        switch newValue {
        case .grenade:
            let orb = Geometry.sphere(0.12, accent, glow: true)
            orb.position = SCNVector3(0.27, -0.12, -0.46)
            model.addChildNode(orb)
        case .melee:
            let baton = Geometry.box(0.09, 0.10, 0.47, Geometry.mint, at: SCNVector3(0.25, -0.10, -0.46), bevel: 0.026)
            baton.eulerAngles.x = 0.29
            model.addChildNode(baton)
        default:
            let length: Float
            switch newValue {
            case .rifle: length = 0.75
            case .sniper: length = 1.04
            case .smg: length = 0.58
            case .shotgun: length = 0.86
            default: length = 0.40
            }
            model.addChildNode(Geometry.box(0.16, 0.16, length, Geometry.ink, at: SCNVector3(0.18, -0.10, -0.23 - length / 2), bevel: 0.027))
            model.addChildNode(Geometry.box(0.10, 0.044, length * 0.48, accent, at: SCNVector3(0.18, 0, -0.28 - length / 2), glow: true))
            if newValue == .sniper {
                let scope = Geometry.cylinder(0.057, 0.25, Geometry.steel)
                scope.eulerAngles.x = .pi / 2
                scope.position = SCNVector3(0.18, 0.10, -0.53)
                model.addChildNode(scope)
            }
        }
        return model
    }
}
