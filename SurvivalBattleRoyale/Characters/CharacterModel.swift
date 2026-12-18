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
    private var motion = HumanoidMotion()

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

    func render(_ actor: Actor, time: Float, delta: Float, pitch: Float, hideBody: Bool, distance: Float) {
        root.isHidden = !actor.alive
        if !actor.alive {
            motion = HumanoidMotion()
            return
        }
        root.position = SCNVector3(actor.position.x, actor.altitude, actor.position.y)
        root.eulerAngles.y = -actor.yaw
        chute.isHidden = !actor.parachute
        suit.isHidden = hideBody
        let pose = motion.sample(actor, delta: delta)
        guard !hideBody else { return }
        body?.updateDetail(distance: distance)

        if actor.equipped != weapon {
            held.removeFromParentNode()
            held = Self.weaponNode(actor.equipped)
            gear.addChildNode(held)
            weapon = actor.equipped
        }
        gear.isHidden = actor.parachute

        let stride = pose.stride
        let prone = pose.prone
        let breath = sin(time * 2.3 + Float(actor.id)) * 0.009
        let pelvis = SIMD3<Float>(0, 0.945, 0.02)
        let pelvisAfterTilt = simd_quatf(angle: pose.bodyTilt, axis: SIMD3(1, 0, 0)).act(pelvis)
        suit.eulerAngles.x = pose.bodyTilt
        suit.simdPosition = SIMD3(0, pose.hipsHeight, 0.02 + prone * 0.16) - pelvisAfterTilt
        joints[.hips]?.eulerAngles.y = -0.065 * stride
        joints[.spine]?.eulerAngles.z = -0.038 * stride
        joints[.chest]?.eulerAngles = SCNVector3(pose.chestTilt, 0.13 * stride, 0.025 * stride)
        joints[.neck]?.eulerAngles.x = prone * 0.51
        joints[.head]?.eulerAngles.x = prone * 0.53 + pitch * 0.43
        poseLeg(.thighL, .kneeL, .ankleL, pose: pose.left)
        poseLeg(.thighR, .kneeR, .ankleR, pose: pose.right)

        let recoil = max(0, 1 - (time - shotTime) * 8)
        let stats = actor.equipped.stats
        let reload = actor.reload > 0 ? sin(min(1, actor.reload / stats.reload) * .pi) : 0
        let striking = actor.equipped == .melee || actor.equipped == .grenade
        gear.eulerAngles = SCNVector3(pitch - pose.bodyTilt - pose.chestTilt - reload * 0.52
                                      + recoil * (striking ? 0.94 : stats.kick * 5.4),
                                      striking && alternate ? -recoil * 0.31 : 0,
                                      reload * 0.41 + stride * 0.035)
        let mountedHeight: Float = joints[.chest] == nil ? 1.34 : 0.077
        gear.position.y = mountedHeight + prone * 0.11
        gear.position.z = breath + prone * 0.061 + recoil * (striking ? -0.10 : stats.kick * 1.5)
        let forward = gear.simdConvertVector(SIMD3<Float>(0, 0, -1), to: suit)
        if actor.parachute {
            poseArms(left: SIMD3(-0.32, 1.62, -0.13), right: SIMD3(0.32, 1.62, -0.13),
                     grip: SIMD3(0, 1, -0.27))
        } else {
            let oneHanded = striking || actor.equipped == .pistol
            let right = gear.simdConvertPosition(SIMD3(0.19, -0.17, oneHanded ? -0.29 : -0.18), to: suit)
            var left = gear.simdConvertPosition(SIMD3(0.05, -0.18, oneHanded ? -0.23 : -0.39), to: suit)
            if striking { left = SIMD3(-0.24, 1.09 - 0.20 * pose.crouch, -0.16 + 0.08 * stride) }
            left.y -= reload * 0.14

            let groundHand = suit.simdConvertPosition(SIMD3<Float>(-0.24, 0.145, -0.39 - 0.13 * stride), from: root)
            let support = max(prone * (striking ? 0.93 : 0.20), pose.bracing * 0.78)
            left += (groundHand - left) * support
            poseArms(left: left, right: right, grip: forward, ground: max(prone, pose.bracing))
        }
    }

    func display(_ angle: Float) {
        root.eulerAngles.y = angle
        chute.isHidden = true
        gear.isHidden = true
        joints[.head]?.eulerAngles.y = 0.10
    }

    private func poseLeg(_ hip: HumanoidJoint, _ knee: HumanoidJoint, _ foot: HumanoidJoint,
                         pose: HumanoidLegPose) {
        joints[hip]?.eulerAngles.x = pose.thigh
        joints[knee]?.eulerAngles.x = pose.knee
        joints[foot]?.eulerAngles.x = pose.ankle
    }

    private func poseArms(left: SIMD3<Float>, right: SIMD3<Float>, grip: SIMD3<Float>, ground: Float = 0) {
        solveArm(.shoulderL, .elbowL, .wristL, target: left, grip: grip, side: -1, ground: ground)
        solveArm(.shoulderR, .elbowR, .wristR, target: right, grip: grip, side: 1, ground: ground)
    }

    private func solveArm(_ shoulderID: HumanoidJoint, _ elbowID: HumanoidJoint, _ handID: HumanoidJoint,
                          target: SIMD3<Float>, grip: SIMD3<Float>, side: Float, ground: Float) {
        guard let shoulder = joints[shoulderID], let elbow = joints[elbowID],
              let hand = joints[handID], let parent = shoulder.parent else { return }
        let start = shoulder.simdPosition
        let destination = parent.simdConvertPosition(target, from: suit)
        let upper = elbow.simdPosition
        let lower = hand.simdPosition
        let lengthA = simd_length(upper)
        let lengthB = simd_length(lower)
        let ray = destination - start
        let rawDistance = simd_length(ray)
        let direction = rawDistance > 0.001 ? ray / rawDistance : simd_normalize(upper + lower)
        let reach = min(lengthA + lengthB - 0.002, max(abs(lengthA - lengthB) + 0.005, rawDistance))
        let uprightPole = SIMD3<Float>(side * 0.83, -0.75, 0.28)
        let floorPole = parent.simdConvertVector(SIMD3<Float>(side * 0.83, -0.75, 0.18), from: root)
        let pole = uprightPole + (floorPole - uprightPole) * ground
        let perpendicular = pole - direction * simd_dot(pole, direction)
        let fallbackAxis = abs(direction.x) < 0.85 ? SIMD3<Float>(1, 0, 0) : SIMD3<Float>(0, 1, 0)
        let bend = simd_length(perpendicular) > 0.001
            ? simd_normalize(perpendicular)
            : simd_normalize(simd_cross(direction, fallbackAxis))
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
