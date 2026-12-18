import SceneKit
import UIKit

final class ArenaScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private let arena: Arena
    private let dynamics = SCNNode()
    private let ring = SCNNode()
    private let ringMarkers = SCNNode()
    private var actors: [CharacterModel] = []
    private var drops: [Int: SCNNode] = [:]
    private var novas: [Int: SCNNode] = [:]
    private var effects: [SCNNode] = []
    private var firstFrame = true
    private let viewModel = SCNNode()
    private var viewWeapon: Weapon?
    private var viewKick: Float = -10

    init(simulation: Simulation) {
        arena = simulation.arena
        let frost = arena.id == .frost
        scene.background.contents = UIColor(hex: frost ? 0x526e7a : 0x887b71)
        scene.fogColor = UIColor(hex: frost ? 0x526e7a : 0x887b71)
        scene.fogStartDistance = 55
        scene.fogEndDistance = 157
        scene.fogDensityExponent = 1.32

        let lens = SCNCamera()
        lens.zNear = 0.075
        lens.zFar = 185
        lens.fieldOfView = 64
        camera.camera = lens
        camera.addChildNode(viewModel)
        scene.rootNode.addChildNode(camera)

        let sunlight = SCNLight()
        sunlight.type = .directional
        sunlight.color = UIColor(hex: 0xffe0b4)
        sunlight.intensity = 840
        sunlight.castsShadow = true
        sunlight.shadowSampleCount = 2
        sunlight.shadowMapSize = CGSize(width: 1024, height: 1024)
        sunlight.shadowRadius = 1.6
        sunlight.shadowColor = UIColor(white: 0.10, alpha: 0.46)
        sunlight.maximumShadowDistance = 44
        let sun = SCNNode()
        sun.light = sunlight
        sun.eulerAngles = SCNVector3(-0.89, -0.64, 0)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 430
        ambient.color = UIColor(hex: 0xb4d0e1)
        let fill = SCNNode()
        fill.light = ambient
        scene.rootNode.addChildNode(fill)

        addTerrain(frost: frost)
        addSites(frost: frost)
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
        update(simulation.state, firstPerson: false, snap: true)
    }

    func render(_ state: MatchState, events: [GameEvent], firstPerson: Bool) {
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
        update(state, firstPerson: firstPerson, snap: false)
    }

    private func update(_ state: MatchState, firstPerson: Bool, snap: Bool) {
        let human = state.actors[0]
        let player = human.alive ? human : state.actors.first { $0.team == 0 && $0.alive } ?? human
        for actor in state.actors {
            let offset = actor.position - player.position
            let altitude = actor.altitude - player.altitude
            let distance = sqrt(offset.x * offset.x + offset.y * offset.y + altitude * altitude)
            actors[actor.id].render(actor, time: state.elapsed, pitch: actor.id == 0 ? state.pitch : 0,
                                    hideBody: actor.id == 0 && firstPerson && !actor.parachute, distance: distance)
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

        let pitch = player.id == 0 ? state.pitch : -0.07
        let forward = facing(player.yaw)
        let right = Point(-forward.y, forward.x)
        let aim = SIMD3(forward.x * cos(pitch), sin(pitch), forward.y * cos(pitch))
        let eye = SIMD3(player.position.x, player.eye, player.position.y)
        var position = eye
        let inFirstPerson = firstPerson && human.alive && !player.parachute
        if !inFirstPerson {
            let distance: Float = player.parachute ? 7.0 : state.aiming ? 2.1 : 3.8
            let width: Float = state.aiming ? 0.43 : 0.68
            let lateral = -forward * distance + right * width
            let backward = SIMD3(lateral.x, player.parachute ? 2.65 : 0.62, lateral.y)
            let length = sqrt(backward.x * backward.x + backward.y * backward.y + backward.z * backward.z)
            let clear = arena.obstruction(from: eye, direction: backward / length, limit: length)
            position = eye + backward / length * max(0.15, clear - 0.14)
        }
        if snap || firstFrame || inFirstPerson {
            camera.simdPosition = position
        } else {
            let movement = position - camera.simdPosition
            camera.simdPosition += movement * 0.44
        }
        let focalPoint = eye + aim * (inFirstPerson ? 35 : 20)
        camera.simdLook(at: focalPoint)
        let fov: CGFloat = state.aiming ? (player.equipped == .sniper ? 31 : 46) : 64
        if let lens = camera.camera { lens.fieldOfView += (fov - lens.fieldOfView) * 0.22 }
        renderViewWeapon(player, time: state.elapsed, visible: inFirstPerson, aiming: state.aiming)
        firstFrame = false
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

    private func addTerrain(frost: Bool) {
        let ground = Geometry.box(190, 1, 190, UIColor(hex: frost ? 0x566d62 : 0x847361),
                                  at: SCNVector3(0, -0.52, 0))
        ground.castsShadow = false
        scene.rootNode.addChildNode(ground)
        let outer = Geometry.box(650, 1, 650, UIColor(hex: frost ? 0x314b5b : 0x6b5d57),
                                 at: SCNVector3(0, -1.85, 0))
        outer.castsShadow = false
        scene.rootNode.addChildNode(outer)
        let marks = SCNNode()
        var random = MatchRandom(seed: frost ? 19 : 22)
        for _ in 0..<115 {
            let x = random.value(-90, 90)
            let z = random.value(-90, 90)
            let size = random.value(1, 6)
            let colors: [UInt32] = frost ? [0x60776c, 0x4d675d, 0x627569] : [0x8d7866, 0x796a59, 0x897766]
            let tint = UIColor(hex: colors[Int.random(in: 0..<colors.count, using: &random)])
            let decal = Geometry.box(size, 0.015, size * 0.66, tint, at: SCNVector3(x, 0.005, z))
            decal.eulerAngles.y = random.value(-.pi, .pi)
            marks.addChildNode(decal)
        }
        let roads = UIColor(hex: frost ? 0x526263 : 0x716657)
        marks.addChildNode(Geometry.box(7.0, 0.018, 175, roads, at: SCNVector3(1, 0.025, 0)))
        marks.addChildNode(Geometry.box(171, 0.019, 5.5, roads, at: SCNVector3(0, 0.027, -13)))
        for index in -13...13 {
            let z = Float(index) * 6
            marks.addChildNode(Geometry.box(0.10, 0.01, 1.9, UIColor(hex: 0x9a9b83), at: SCNVector3(1, 0.043, z)))
        }
        let terrain = marks.flattenedClone()
        terrain.castsShadow = false
        scene.rootNode.addChildNode(terrain)
    }

    private func addSites(frost: Bool) {
        var chunks: [Int: SCNNode] = [:]
        for feature in arena.cover {
            let x = Int((feature.position.x + 96) / 24)
            let z = Int((feature.position.y + 96) / 24)
            let key = x * 16 + z
            let chunk = chunks[key, default: SCNNode()]
            chunks[key] = chunk
            let node = coverNode(feature, frost: frost)
            node.position = SCNVector3(feature.position.x, 0, feature.position.y)
            chunk.addChildNode(node)
        }
        for chunk in chunks.values {
            scene.rootNode.addChildNode(chunk.flattenedClone())
        }
    }

    private func coverNode(_ feature: Cover, frost: Bool) -> SCNNode {
        let root = SCNNode()
        let w = feature.halfSize.x * 2
        let h = feature.height
        let d = feature.halfSize.y * 2
        switch feature.style {
        case .building:
            let concrete = UIColor(hex: frost ? 0x687b79 : 0x988479)
            root.addChildNode(Geometry.box(w, h, d, concrete, at: SCNVector3(0, h / 2, 0), bevel: 0.07))
            root.addChildNode(Geometry.box(w + 0.27, 0.15, d + 0.26, Geometry.ink, at: SCNVector3(0, h, 0)))
            for side: Float in [-1, 1] {
                root.addChildNode(Geometry.box(w * 0.76, 0.11, 0.08, Geometry.brass, at: SCNVector3(0, 3.6, side * (d / 2 + 0.03))))
                for pane in -1...1 {
                    let x = Float(pane) * w * 0.24
                    root.addChildNode(Geometry.box(0.9, 0.6, 0.09, Geometry.ink, at: SCNVector3(x, 2.56, side * (d / 2 + 0.06))))
                    root.addChildNode(Geometry.box(0.76, 0.045, 0.10, Geometry.mint, at: SCNVector3(x, 2.36, side * (d / 2 + 0.07)), glow: true))
                }
            }
        case .container:
            let tint = UIColor(hex: frost ? 0x478086 : 0xa76847)
            root.addChildNode(Geometry.box(w, h, d, tint, at: SCNVector3(0, h / 2, 0), bevel: 0.045))
            for idx in -4...4 {
                let x = Float(idx) * w * 0.095
                for side: Float in [-1, 1] {
                    root.addChildNode(Geometry.box(0.095, h * 0.84, 0.07, Geometry.steel,
                                                   at: SCNVector3(x, h / 2, side * d / 2)))
                }
            }
            root.addChildNode(Geometry.box(w + 0.06, 0.12, d + 0.07, Geometry.ink, at: SCNVector3(0, h - 0.08, 0)))
        case .barrier:
            root.addChildNode(Geometry.box(w, h, d, Geometry.steel, at: SCNVector3(0, h / 2, 0), bevel: 0.045))
            root.addChildNode(Geometry.box(w * 0.8, 0.085, d + 0.025, Geometry.brass, at: SCNVector3(0, h - 0.18, 0)))
        case .rock:
            let rock = Geometry.sphere(1, UIColor(hex: frost ? 0x657471 : 0x947c6e))
            rock.scale = SCNVector3(w * 0.62, h * 0.57, d * 0.64)
            rock.position.y = h * 0.35
            root.addChildNode(rock)
        case .tree:
            let trunk = Geometry.cylinder(0.28, h * 0.68, UIColor(hex: 0x454c45))
            trunk.position.y = h * 0.34
            root.addChildNode(trunk)
            for tier in 0..<3 {
                let step = Float(tier)
                let geometry = SCNCone(topRadius: 0, bottomRadius: CGFloat(1.46 - step * 0.27), height: CGFloat(h * 0.53))
                geometry.radialSegmentCount = 7
                let crown = Geometry.paint(geometry, UIColor(hex: frost ? 0x315b54 : 0x696451))
                crown.position.y = h * (0.42 + step * 0.16)
                root.addChildNode(crown)
            }
        }
        return root
    }
}
