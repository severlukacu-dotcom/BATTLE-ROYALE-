import SceneKit
import UIKit

final class CharacterModel {
    let root = SCNNode()
    private let suit = SCNNode()
    private let torso = SCNNode()
    private let arms = SCNNode()
    private let leftLeg = SCNNode()
    private let rightLeg = SCNNode()
    private let chute = SCNNode()
    private var held = SCNNode()
    private var weapon: Weapon?
    private var kick: Float = -10
    private var reload: Float = 0
    private var alternate = false

    init(outfit: Outfit, friendly: Bool) {
        let shell = UIColor(hex: outfit == .atlas ? 0x356368 : outfit == .ember ? 0x884c40 : 0x555973)
        let trim = friendly ? Geometry.mint : Geometry.brass
        let dark = Geometry.ink
        root.addChildNode(suit)
        suit.addChildNode(torso)
        torso.addChildNode(Geometry.box(0.61, 0.56, 0.37, shell, at: SCNVector3(0, 1.11, 0), bevel: 0.09))
        torso.addChildNode(Geometry.box(0.5, 0.26, 0.15, dark, at: SCNVector3(0, 0.88, 0.05), bevel: 0.035))
        let pack = Geometry.box(0.42, 0.43, 0.20, dark, at: SCNVector3(0, 1.13, 0.25), bevel: 0.05)
        pack.addChildNode(Geometry.box(0.26, 0.040, 0.015, trim, at: SCNVector3(0, 0.04, 0.105), glow: true))
        torso.addChildNode(pack)

        let helmet = Geometry.box(0.42, 0.39, 0.42, dark, at: SCNVector3(0, 1.57, -0.01), bevel: 0.095)
        helmet.addChildNode(Geometry.box(0.34, 0.075, 0.025, trim, at: SCNVector3(0, 0.01, -0.206), bevel: 0.01, glow: true))
        torso.addChildNode(helmet)

        let legs: [(SCNNode, Float)] = [(leftLeg, -1), (rightLeg, 1)]
        for (node, side) in legs {
            node.position = SCNVector3(side * 0.15, 0.83, 0)
            node.addChildNode(Geometry.box(0.23, 0.61, 0.24, shell, at: SCNVector3(0, -0.32, 0), bevel: 0.045))
            node.addChildNode(Geometry.box(0.255, 0.17, 0.33, dark, at: SCNVector3(0, -0.73, -0.045), bevel: 0.035))
            suit.addChildNode(node)
        }

        arms.position = SCNVector3(0, 1.26, 0)
        for side: Float in [-1, 1] {
            let fore = Geometry.box(0.20, 0.22, 0.56, shell, at: SCNVector3(side * 0.34, -0.12, -0.18), bevel: 0.045)
            fore.eulerAngles.y = side * 0.23
            arms.addChildNode(fore)
            arms.addChildNode(Geometry.box(0.145, 0.05, 0.14, trim, at: SCNVector3(side * 0.35, 0.005, -0.03), glow: true))
        }
        torso.addChildNode(arms)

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
        if time - kick > 0.04 { alternate.toggle() }
        kick = time
    }

    func animateReload(at time: Float) { reload = time }

    func render(_ actor: Actor, time: Float, pitch: Float, hideBody: Bool) {
        root.isHidden = !actor.alive
        suit.isHidden = hideBody
        root.position = SCNVector3(actor.position.x, actor.altitude, actor.position.y)
        root.eulerAngles.y = -actor.yaw
        chute.isHidden = !actor.parachute
        if actor.equipped != weapon { setWeapon(actor.equipped) }

        let stride = actor.moving && !actor.parachute ? sin(time * (actor.stance == .prone ? 6 : 12) + Float(actor.id)) : 0
        let recoil = max(0, 1 - (time - kick) * 9)
        let reloading = actor.reload > 0 ? sin(min(1, max(0, (time - reload) / actor.equipped.stats.reload)) * .pi) : 0
        suit.eulerAngles.x = actor.stance == .prone ? -.pi / 2.15 : actor.parachute ? 0.15 : 0
        suit.position.y = actor.stance == .prone ? 0.34 : actor.stance == .crouching ? -0.39 : 0
        torso.position.y = abs(stride) * 0.045
        leftLeg.eulerAngles.x = actor.altitude > 0 ? 0.42 : stride * 0.67 + (actor.stance == .crouching ? 0.46 : 0)
        rightLeg.eulerAngles.x = actor.altitude > 0 ? -0.34 : -stride * 0.67 - (actor.stance == .crouching ? 0.25 : 0)
        let strike = actor.equipped == .melee || actor.equipped == .grenade
        arms.eulerAngles.x = actor.parachute ? -1.1 :
            pitch + reloading * 0.92 - recoil * (strike ? 1.25 : actor.equipped.stats.kick * 4.4)
        arms.eulerAngles.z = reloading * 0.29 + (strike && alternate ? recoil * 0.3 : 0)
        arms.position.z = recoil * (strike ? -0.15 : actor.equipped.stats.kick * 1.25)
        held.isHidden = actor.parachute
    }

    private func setWeapon(_ newValue: Weapon) {
        held.removeFromParentNode()
        held = Self.weaponNode(newValue)
        arms.addChildNode(held)
        weapon = newValue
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
