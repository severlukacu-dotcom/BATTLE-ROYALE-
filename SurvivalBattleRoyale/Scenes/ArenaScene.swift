import SceneKit
import UIKit

final class ArenaScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private(set) var aimDisplay = AimDisplay()
    private let arena: Arena
    private let landscape: ArenaLandscape
    private var cameraRig = MatchCamera()
    private let dynamics = SCNNode()
    private let ring = SCNNode()
    private let ringMarkers = SCNNode()
    private var actors: [CharacterModel] = []
    private var drops: [Int: SCNNode] = [:]
    private var novas: [Int: SCNNode] = [:]
    private var effects: [SCNNode] = []
    private let viewModel = SCNNode()
    private var viewWeapon: Weapon?
    private var viewKick: Float = -10

    init(simulation: Simulation) {
        arena = simulation.arena
        landscape = ArenaLandscape(arena: arena, scene: scene)

        let lens = SCNCamera()
        lens.zNear = 0.065
        lens.zFar = 185
        lens.fieldOfView = 64
        lens.projectionDirection = .vertical
        camera.camera = lens
        camera.addChildNode(viewModel)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(dynamics)
        for actor in simulation.state.actors {
            let model = CharacterModel(outfit: actor.outfit, friendly: actor.team == 0)
            actors.append(model)
            dynamics.addChildNode(model.root)
        }
        let torus = SCNTorus(ringRadius: 1, pipeRadius: 0.003)
        torus.ringSegmentCount = 112
        torus.pipeSegmentCount = 5
        let track = Geometry.paint(torus, Geometry.mint, glow: true)
        track.castsShadow = false
        ring.addChildNode(track)
        dynamics.addChildNode(ring)
        for _ in 0..<40 {
            let marker = Geometry.box(0.085, 1, 0.085, Geometry.mint, glow: true)
            marker.opacity = 0.43
            marker.castsShadow = false
            ringMarkers.addChildNode(marker)
        }
        dynamics.addChildNode(ringMarkers)
        update(simulation.state, firstPerson: false, delta: 0)
    }

    func render(_ state: MatchState, events: [GameEvent], firstPerson: Bool, delta: Float) {
        for event in events {
            switch event {
            case let .shot(actor, weapon, from, to, hit):
                actors[actor].animateShot(at: state.elapsed)
                if actor == 0 { viewKick = state.elapsed }
                if weapon != .grenade && weapon != .melee {
                    let trace = Geometry.beam(from: from, to: to, width: weapon == .sniper ? 0.038 : 0.022,
                                              color: actor == 0 ? Geometry.mint : Geometry.brass)
                    emit(trace, lifetime: 0.11)
                    let flash = Geometry.sphere(0.082, Geometry.brass, glow: true)
                    flash.simdPosition = from + (to - from) * 0.012
                    emit(flash, lifetime: 0.075)
                    if hit {
                        let impact = Geometry.sphere(0.105, Geometry.brass, glow: true)
                        impact.simdPosition = to
                        emit(impact, lifetime: 0.14)
                    }
                }
            case .reload:
                break
            case let .explosion(position):
                let flash = Geometry.sphere(0.72, Geometry.brass, glow: true)
                flash.position = SCNVector3(position.x, 0.65, position.y)
                emit(flash, lifetime: 0.38, expanding: true)
            case .damage, .pickup:
                break
            }
        }
        update(state, firstPerson: firstPerson, delta: delta)
    }

    private func update(_ state: MatchState, firstPerson: Bool, delta: Float) {
        let human = state.actors[0]
        let player = human.alive ? human : state.actors.first { $0.team == 0 && $0.alive } ?? human
        let aiming = player.id == 0 && state.aiming
        let pitch = player.id == 0 ? state.pitch : -0.07
        let frame = cameraRig.update(arena: arena, subject: player, pitch: pitch, aiming: aiming,
                                     preferFirstPerson: firstPerson && human.alive, delta: delta)
        landscape.update(around: player.position)
        for actor in state.actors {
            let offset = actor.position - player.position
            let altitude = actor.altitude - player.altitude
            let distance = sqrt(offset.x * offset.x + offset.y * offset.y + altitude * altitude)
            actors[actor.id].render(actor, time: state.elapsed, delta: delta, pitch: actor.id == 0 ? state.pitch : 0,
                                    hideBody: actor.id == player.id && frame.hideFollowedBody, distance: distance)
        }
        let activeDrops = Set(state.drops.map(\.id))
        for id in Array(drops.keys) where !activeDrops.contains(id) {
            drops.removeValue(forKey: id)?.removeFromParentNode()
        }
        for drop in state.drops where drops[drop.id] == nil {
            let node = lootNode(drop)
            dynamics.addChildNode(node)
            drops[drop.id] = node
        }
        let activeNovas = Set(state.novas.map(\.id))
        for id in Array(novas.keys) where !activeNovas.contains(id) {
            novas.removeValue(forKey: id)?.removeFromParentNode()
        }
        for nova in state.novas {
            let node: SCNNode
            if let current = novas[nova.id] {
                node = current
            } else {
                node = Geometry.sphere(0.19, Geometry.brass, glow: true)
                dynamics.addChildNode(node)
                novas[nova.id] = node
            }
            let t = nova.time / nova.duration
            let point = nova.origin + (nova.target - nova.origin) * t
            node.position = SCNVector3(point.x, 0.4 + sin(t * .pi) * 4.5, point.y)
        }

        ring.isHidden = !state.config.mode.battleRoyale
        ringMarkers.isHidden = ring.isHidden
        if !ring.isHidden {
            let zone = state.zone
            ring.position = SCNVector3(zone.center.x, 0.09, zone.center.y)
            ring.scale = SCNVector3(zone.radius, 1, zone.radius)
            ringMarkers.position = ring.position
            for (index, marker) in ringMarkers.childNodes.enumerated() {
                let offset = facing(Float(index) * .pi / 20) * zone.radius
                marker.position = SCNVector3(offset.x, 0.55, offset.y)
            }
        }

        aimDisplay = frame.aimDisplay
        camera.simdPosition = frame.position
        camera.simdLook(at: frame.focus)
        camera.camera?.fieldOfView = CGFloat(frame.fieldOfView)
        renderViewWeapon(player, time: state.elapsed, visible: frame.firstPerson, aiming: aiming)
    }

    private func renderViewWeapon(_ player: Actor, time: Float, visible: Bool, aiming: Bool) {
        viewModel.isHidden = !visible || (aiming && player.equipped == .sniper)
        guard !viewModel.isHidden else { return }
        if viewWeapon != player.equipped {
            viewModel.childNodes.forEach { $0.removeFromParentNode() }
            let weapon = CharacterModel.weaponNode(player.equipped)
            weapon.scale = SCNVector3(0.50, 0.50, 0.50)
            weapon.castsShadow = false
            viewModel.addChildNode(weapon)
            viewWeapon = player.equipped
        }
        let bounce: Float = player.moving ? sin(time * 12) * 0.017 : 0
        let kick = max(0, 1 - (time - viewKick) * 11)
        let reload = player.reload > 0 ? sin(player.reload / player.equipped.stats.reload * .pi) : 0
        viewModel.position = SCNVector3(aiming ? 0.015 : 0.12, -0.17 + bounce - reload * 0.12, -0.31 + kick * 0.08)
        viewModel.eulerAngles = SCNVector3(kick * 0.23 - reload * 0.56, 0, reload * 0.16)
    }

    private func emit(_ node: SCNNode, lifetime: TimeInterval, expanding: Bool = false) {
        effects.removeAll { $0.parent == nil }
        if effects.count >= 42 { effects.removeFirst().removeFromParentNode() }
        node.castsShadow = false
        dynamics.addChildNode(node)
        effects.append(node)
        let fade = SCNAction.fadeOut(duration: lifetime)
        let action = expanding ? SCNAction.group([fade, .scale(to: 4.8, duration: lifetime)]) : fade
        node.runAction(.sequence([action, .removeFromParentNode()]))
    }

    private func lootNode(_ drop: Drop) -> SCNNode {
        let tint: UIColor
        switch drop.item {
        case .weapon: tint = Geometry.brass
        case .ammo: tint = UIColor(hex: 0x8eabe6)
        case .armor: tint = Geometry.mint
        case .medkit: tint = UIColor(hex: 0x99e489)
        }
        let base = SCNNode()
        base.position = SCNVector3(drop.position.x, 0, drop.position.y)
        let pad = Geometry.cylinder(0.53, 0.055, Geometry.ink)
        pad.position.y = 0.03
        base.addChildNode(pad)
        base.addChildNode(Geometry.box(0.56, 0.21, 0.34, tint, at: SCNVector3(0, 0.18, 0), bevel: 0.044, glow: true))
        let beacon = Geometry.box(0.024, 0.86, 0.024, tint, at: SCNVector3(0, 0.60, 0), glow: true)
        beacon.opacity = 0.7
        beacon.castsShadow = false
        base.addChildNode(beacon)
        return base
    }
}
