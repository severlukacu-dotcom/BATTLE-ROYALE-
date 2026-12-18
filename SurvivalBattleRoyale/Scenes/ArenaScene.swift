import SceneKit
import UIKit

final class ArenaScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private(set) var sight: CameraSight?
    private(set) var optic: WeaponOptic?
    private let arena: Arena
    private let landscape: ArenaLandscape
    private var cameraRig = MatchCamera()
    var targetFPS = 30
    var aspect: Float = 2.4
    private(set) var budget = CombatBudget()
    private var lastRingRadius: Float = -1
    private var lastRingCenter: Point?
    private var nextDropID = -1
    private let dynamics = SCNNode()
    private let ring = SCNNode()
    private let ringMarkers = SCNNode()
    private var actors: [CharacterModel] = []
    private var drops: [Int: SCNNode] = [:]
    private var novas: [Int: SCNNode] = [:]
    private lazy var effects = BattleEffects(parent: dynamics)
    private let viewModel = SCNNode()
    private let viewScale: Float = 0.56
    private var viewWeapon: WeaponModel?
    private var viewKick: Float = -10

    init(simulation: Simulation) {
        arena = simulation.arena
        landscape = ArenaLandscape(arena: arena, scene: scene)
        if let sky = scene.background.contents as? [UIImage] {
            scene.lightingEnvironment.contents = sky
            scene.lightingEnvironment.intensity = 0.68
        }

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
        _ = update(simulation.state, firstPerson: false, delta: 0, interpolation: 0)
    }

    func useUltraShadowBudget(_ reduced: Bool?) {
        landscape.useUltraShadowBudget(reduced)
    }

    func prepareCombat(on renderer: SCNSceneRenderer) {
        // Use the descent to upload the shared geometry and textures. Never
        // synchronously wait for a weapon or impact texture on a shot.
        let templates = WeaponModel.combatTemplates + effects.templates
        renderer.prepare(templates, completionHandler: nil)
    }

    func shotCamera(firstPerson: Bool) -> ShotCameraRequest {
        ShotCameraRequest(rig: cameraRig, firstPerson: firstPerson)
    }

    func render(_ state: MatchState, events: [GameEvent], firstPerson: Bool, delta: Float, interpolation: Float = 0) {
        for event in events {
            if case let .shot(shot) = event {
                actors[shot.actor].animateShot(at: state.elapsed)
                if shot.actor == 0 { viewKick = state.elapsed }
            }
        }
        let viewer = state.actors.first(where: { $0.alive && $0.team == 0 }) ?? state.actors[0]
        budget.update(actors: state.actors, viewer: viewer, events: events, time: state.elapsed + interpolation,
                      delta: delta, targetFPS: targetFPS)
        let view = update(state, firstPerson: firstPerson, delta: delta, interpolation: interpolation)
        guard !events.isEmpty else { return }
        for event in events {
            switch event {
            case let .shot(shot):
                let localFPS = (firstPerson || optic != nil) && shot.actor == 0 && viewer.id == 0 && viewer.alive && !viewer.parachute
                let weapon = localFPS ? (viewModel.isHidden ? nil : viewWeapon) : actors[shot.actor].mountedWeapon
                effects.shot(shot, weapon: weapon?.weapon == shot.weapon ? weapon : nil,
                             viewer: viewer, firstPerson: localFPS, view: view)
            case let .explosion(position):
                effects.explosion(at: position)
            case .reload, .damage, .pickup:
                break
            }
        }
    }

    private func update(_ state: MatchState, firstPerson: Bool, delta: Float, interpolation: Float) -> CombatView {
        let human = state.actors[0]
        let player = human.alive ? human : state.actors.first { $0.team == 0 && $0.alive } ?? human
        let aiming = player.id == 0 && state.aiming
        let pitch = player.id == 0 ? state.pitch : -0.07
        let frame = cameraRig.update(arena: arena, subject: player, pitch: pitch, aiming: aiming,
                                     preferFirstPerson: firstPerson && human.alive, delta: delta)
        let renderTime = state.elapsed + interpolation
        let view = CombatView(frame: frame, aspect: aspect, busy: budget.busy)
        effects.advance(to: renderTime, busy: budget.busy)
        landscape.update(around: player.position, busy: budget.busy)
        for actor in state.actors {
            actors[actor.id].render(actor, time: renderTime, interpolation: interpolation,
                                    pitch: actor.id == 0 ? state.pitch : 0, viewer: player, view: view)
        }
        // New drops always consume a unique ID, including same-count weapon swaps.
        if drops.count != state.drops.count || nextDropID != state.nextID {
            nextDropID = state.nextID
            let activeDrops = Set(state.drops.map(\.id))
            for id in Array(drops.keys) where !activeDrops.contains(id) {
                drops.removeValue(forKey: id)?.removeFromParentNode()
            }
            for drop in state.drops where drops[drop.id] == nil {
                let node = lootNode(drop)
                dynamics.addChildNode(node)
                drops[drop.id] = node
            }
        }
        if !novas.isEmpty {
            for id in Array(novas.keys) where !state.novas.contains(where: { $0.id == id }) {
                novas.removeValue(forKey: id)?.removeFromParentNode()
            }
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
        if !ring.isHidden && (lastRingRadius != state.zone.radius || lastRingCenter != state.zone.center) {
            let zone = state.zone
            lastRingRadius = zone.radius
            lastRingCenter = zone.center
            ring.position = SCNVector3(zone.center.x, 0.09, zone.center.y)
            ring.scale = SCNVector3(zone.radius, 1, zone.radius)
            ringMarkers.position = ring.position
            for (index, marker) in ringMarkers.childNodes.enumerated() {
                let offset = facing(Float(index) * .pi / 20) * zone.radius
                marker.position = SCNVector3(offset.x, 0.55, offset.y)
            }
        }

        sight = frame.sight
        optic = frame.optic
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        camera.simdTransform = frame.transform
        camera.camera?.fieldOfView = CGFloat(frame.fieldOfView)
        renderViewWeapon(player, time: renderTime, interpolation: interpolation,
                         visible: frame.firstPerson && optic != .scope)
        SCNTransaction.commit()
        return view
    }

    private func renderViewWeapon(_ player: Actor, time: Float, interpolation: Float, visible: Bool) {
        viewModel.isHidden = !visible
        guard !viewModel.isHidden else { return }
        if viewWeapon?.weapon != player.equipped {
            viewWeapon?.root.removeFromParentNode()
            let newWeapon = WeaponModel(player.equipped, firstPerson: true)
            newWeapon.root.simdScale = SIMD3(repeating: viewScale)
            viewModel.addChildNode(newWeapon.root)
            viewWeapon = newWeapon
        }
        let motion = WeaponMotion.sample(player.equipped, reload: max(0, player.reload - interpolation),
                                         sinceShot: time - viewKick)
        viewWeapon?.pose(motion)
        if let mount = optic?.mount {
            // Only allow the model to slide along the sight axis during recoil.
            viewModel.simdPosition = mount.cameraOffset(scale: viewScale, recoil: motion.recoil)
            viewModel.eulerAngles = SCNVector3Zero
        } else {
            let bounce: Float = player.moving ? sin(time * 11.8) * 0.014 : 0
            viewModel.position = SCNVector3(0.134, -0.185 + bounce - motion.dip * 0.76,
                                            -0.31 + motion.recoil * 0.079)
            viewModel.eulerAngles = SCNVector3(motion.recoil * 0.17 + motion.tilt, -0.042, motion.roll)
        }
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
