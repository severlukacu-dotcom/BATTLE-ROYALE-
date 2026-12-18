import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif
#if canImport(SceneKit)
import SceneKit
#endif

@main
struct SimulationSmoke {
    static func main() throws {
        try movementLootAndResume()
        try combatAndZone()
        modes()
        cameraAndLandscape()
        horizonAndOptics()
        fireDragAndPosture()
        try centeredSightAndWeaponMotion()
        scopeAndAudio()
        adaptiveRendering()
        crowdedLanding()
        coverEquivalence()
        print("Simulation smoke tests passed.")
    }

    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            FileHandle.standardError.write(Data((message + "\n").utf8))
            exit(1)
        }
    }

    static func advance(_ simulation: Simulation, frames: Int, input: Controls = Controls()) {
        for _ in 0..<frames {
            simulation.update(1.0 / 30.0, controls: input)
            simulation.events.removeAll(keepingCapacity: true)
        }
    }

    static func movementLootAndResume() throws {
        let simulation = Simulation(config: .init(), seed: 34)
        require(simulation.player.parachute && simulation.state.actors.count == 16, "Solo must start with a parachute and 15 bots.")
        simulation.perform(.jump)
        advance(simulation, frames: 100)
        require(!simulation.player.parachute && simulation.player.altitude == 0, "Fast descent did not land on the map.")

        let pistol = simulation.state.drops.first { $0.item == .weapon(.pistol) }!
        simulation.state.actors[0].position = pistol.position
        simulation.perform(.interact)
        require(simulation.player.equipped == .pistol, "Loot interaction did not equip the nearby weapon.")
        simulation.fire(0, pitch: 0)
        require(simulation.player.slots[1].ammo == 9, "Shooting did not consume ammunition.")
        simulation.perform(.reload)
        advance(simulation, frames: 40)
        require(simulation.player.slots[1].ammo == 10 && simulation.player.slots[1].reserve == 39, "Reload did not transfer ammo from reserve.")

        simulation.perform(.crouch)
        require(simulation.player.stance == .crouching, "Crouch action failed.")
        simulation.perform(.prone)
        require(simulation.player.stance == .prone, "Prone action failed.")
        simulation.perform(.prone)
        simulation.perform(.jump)
        advance(simulation, frames: 1)
        require(simulation.player.altitude > 0, "Jump did not raise the player's altitude.")
        advance(simulation, frames: 26)
        let previous = simulation.player.position
        advance(simulation, frames: 7, input: Controls(move: Point(0, -1)))
        require(magnitude(simulation.player.position - previous) > 0.8, "Movement input did not move the player.")

        simulation.state.actors[0].health = 40
        simulation.state.actors[0].medkits = 1
        simulation.perform(.heal)
        require(simulation.player.health == 88 && simulation.player.medkits == 0, "Medkit consumption failed.")

        let saved = try JSONEncoder().encode(simulation.state)
        let resumed = Simulation(snapshot: try JSONDecoder().decode(MatchState.self, from: saved))
        require(resumed.state.id == simulation.state.id && resumed.player.position == simulation.player.position &&
                resumed.player.slots == simulation.player.slots && resumed.state.drops.count == simulation.state.drops.count,
                "Saving and restoring a match changed its state.")
    }

    static func combatAndZone() throws {
        let simulation = Simulation(config: .init(), seed: 77)
        simulation.state.actors[0].position = .zero
        simulation.state.actors[0].parachute = false
        simulation.state.actors[0].altitude = 0
        simulation.state.actors[0].slots.append(.init(.sniper))
        simulation.state.actors[0].selected = 1
        for index in simulation.state.actors.indices.dropFirst() { simulation.state.actors[index].health = 0 }
        simulation.state.actors[1].parachute = false
        simulation.state.actors[1].altitude = 0
        simulation.state.actors[1].position = Point(0, -7)
        simulation.state.actors[1].health = 17
        simulation.state.aiming = true
        simulation.fire(0, pitch: 0)
        require(!simulation.state.actors[1].alive && simulation.player.kills == 1, "A shot did not eliminate a visible opponent.")
        advance(simulation, frames: 1)
        require(simulation.state.outcome == .victory, "The last team standing did not win.")

        let zone = Simulation(config: .init(), seed: 55)
        zone.state.actors[0].parachute = false
        zone.state.actors[0].altitude = 0
        zone.state.actors[0].position = zone.arena.openPoint(Point(66, 60))
        zone.state.actors[0].armor = 60
        zone.state.zone.countdown = 0.01
        advance(zone, frames: 310)
        require(zone.state.zone.stage == 1 && zone.state.zone.radius < 99, "The zone did not start to shrink.")
        require(zone.player.health < 100 && zone.player.armor == 60, "Zone damage did not reduce health independently of armor.")
        zone.state.actors[0].health = 0
        advance(zone, frames: 1)
        require(zone.state.outcome == .defeat, "A defeated Solo player did not receive a defeat result.")
    }

    static func cameraAndLandscape() {
        for id in ArenaID.allCases {
            let arena = Arena(id)
            let terrain = ArenaArt(arena: arena)
            let tiles = terrain.makeTiles()
            let meshes = tiles.flatMap(\.meshes)
            require(tiles.contains { $0.decoration }, "Vegetation tiles are missing for \(id).")
            require(Set(meshes.map(\.material)).contains(.glass), "Building meshes are missing for \(id).")
            require(meshes.count > 200 && meshes.allSatisfy { mesh in
                !mesh.indices.isEmpty && mesh.indices.count.isMultiple(of: 3) &&
                    mesh.indices.allSatisfy { Int($0) < mesh.vertices.count } &&
                    mesh.vertices.allSatisfy { $0.position.y.isFinite }
            }, "Invalid landscape buffers for \(id).")
            require(meshes.reduce(0) { $0 + $1.indices.count / 3 } < 250_000, "Landscape triangle budget exceeded.")
            for x in stride(from: -92, through: 92, by: 4) {
                for z in stride(from: -92, through: 92, by: 4) {
                    require(abs(terrain.height(at: Point(Float(x), Float(z)))) < 0.05,
                            "The playable landscape must align with the existing collision plane.")
                }
            }

            let house = arena.cover[0]
            let wall = house.position.y - house.halfSize.y
            let near = Point(house.position.x, wall - 0.48)
            var player = Actor(id: 0, team: 0, outfit: .atlas, position: near, spawn: near)
            player.slots.append(.init(.rifle))
            player.selected = 1
            var camera = MatchCamera()
            let close = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                      preferFirstPerson: false, delta: 0)
            require(close.position.z < wall - 0.19 && close.hideFollowedBody, "TPS camera overlapped the wall.")
            player.position.y = wall - 7
            let released = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                         preferFirstPerson: false, delta: 1.0 / 30)
            require(released.position.z - player.position.y < 1.3, "The camera snapped outward after leaving cover.")
            var open = released
            for _ in 0..<30 {
                open = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                     preferFirstPerson: false, delta: 1.0 / 30)
            }
            require(open.position.z - player.position.y > 3.2, "TPS shoulder spacing did not recover.")

            let fps = camera.update(arena: arena, subject: player, pitch: 0, aiming: true,
                                    preferFirstPerson: true, delta: 0)
            require(fps.firstPerson && fps.position == SIMD3(player.position.x, player.eye, player.position.y),
                    "FPS camera left the simulation's eye position.")
            require(fps.sight.direction == SIMD3(0, 0, -1),
                    "FPS aim diverged from the simulation ray.")
            player.yaw = .pi
            let tps = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                    preferFirstPerson: false, delta: 0)
            let direction = tps.sight.direction
            require(!tps.firstPerson && abs(direction.x) < 0.001 && abs(direction.y) < 0.001 && direction.z > 0.999,
                    "A nearby wall changed the TPS camera's look direction.")
            require(tps.sight.position == tps.position && tps.sight.direction.z > 0.999,
                    "The firing sight did not follow the center of the camera.")

            player.position.y = wall - 3
            player.yaw = 2.48
            let turned = camera.update(arena: arena, subject: player, pitch: -0.30, aiming: false,
                                       preferFirstPerson: false, delta: 1.0 / 60)
            let heading = facing(player.yaw)
            let actual = turned.sight.direction
            require(abs(actual.x - heading.x * cos(0.30)) < 0.001 &&
                    abs(actual.z - heading.y * cos(0.30)) < 0.001 && abs(actual.y + sin(0.30)) < 0.001,
                    "A fast turn, or an obstruction behind the player, disturbed the TPS pan.")

            player.parachute = true
            player.altitude = 32
            let canopy = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                       preferFirstPerson: true, delta: 1.0 / 30)
            require(!canopy.firstPerson && canopy.sight.direction.y < 0, "Parachute camera did not look toward the ground.")
        }
    }

    static func horizonAndOptics() {
        let simulation = Simulation(config: .init(mode: .training), seed: 412)
        var input = TouchInput()
        input.beginLook()
        for _ in 0..<480 {
            input.drag(Point(9, 1), sensitivity: 1, aiming: false, onFireButton: false)
            input.drag(Point(0, 0.5), sensitivity: 1, aiming: false, onFireButton: false)
        }
        let pan = input.takeLook()
        require(pan.x > 6 * Float.pi && pan.y == 0, "Horizontal panning accumulated vertical drift.")
        input.drag(Point(2, -5), sensitivity: 1, aiming: false, onFireButton: false)
        require(input.takeLook().y > 0, "Panning prevented an intentional upward swipe.")
        input.drag(Point(12, 0), sensitivity: 1, aiming: false, onFireButton: false)
        input.drag(Point(12, 1), sensitivity: 1, aiming: true, optic: .tube, onFireButton: true)
        require(input.takeLook().y < 0, "A pan suppressed fine recoil control on the fire button.")
        input.beginLook()
        input.drag(Point(0, 0.5), sensitivity: 1, aiming: true, optic: .scope, onFireButton: false)
        require(input.takeLook().y < 0, "A new gesture inherited the last pan lock.")

        func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
            a.x * b.x + a.y * b.y + a.z * b.z
        }
        var rig = MatchCamera()
        var actor = simulation.player
        #if canImport(SceneKit)
        let node = SCNNode()
        node.camera = SCNCamera()
        #endif
        let wall = simulation.arena.cover[0]
        actor.position = wall.position - Point(0, wall.halfSize.y + 0.51)
        for fps in [false, true] {
            for weapon in Weapon.allCases {
                actor.slots[actor.selected] = WeaponSlot(weapon)
                let eye = SIMD3(actor.position.x, actor.eye, actor.position.y)
                for turn in 0..<360 {
                    actor.yaw = Float(turn) * .pi / 30 - 6 * .pi
                    let pitch: Float = [-0.85, -0.09, 0, 0.62][turn / 90]
                    let aim = turn >= 120
                    let frame = rig.update(arena: simulation.arena, subject: actor, pitch: pitch, aiming: aim,
                                           preferFirstPerson: fps, delta: 1.0 / 60)
                    let ray = frame.sight.direction
                    require(frame.right.y == 0 && frame.up.y > 0 &&
                            abs(dot(frame.up, frame.right)) < 0.00001 && abs(dot(frame.up, ray)) < 0.00001 &&
                            abs(dot(frame.right, ray)) < 0.00001 && abs(dot(ray, ray) - 1) < 0.00001 &&
                            abs(ray.y - sin(pitch)) < 0.00001, "A turn rolled or tilted the horizon.")
                    #if canImport(simd)
                    let camera = frame.transform
                    require(camera.columns.0.y == 0 && camera.columns.1.y > 0 &&
                            abs(simd_determinant(camera) - 1) < 0.00001 &&
                            camera * SIMD4<Float>(0, 0, -1, 0) == SIMD4(ray, 0),
                            "SceneKit transform rolled, reflected or diverged from the shot axis.")
                    #if canImport(SceneKit)
                    node.simdTransform = camera
                    require(abs(node.simdWorldRight.y) < 0.00001 && node.simdWorldUp.y > 0 &&
                            simd_distance(node.simdWorldFront, ray) < 0.00001,
                            "The SceneKit camera lost its horizon or reticle direction during rotation.")
                    #endif
                    #endif
                    require(frame.optic == (aim ? weapon.optic : nil), "Wrong sight after switching weapons.")
                    if aim && weapon.firearm {
                        require(frame.firstPerson && frame.hideFollowedBody && frame.position == eye &&
                                frame.optic != nil, "Aim did not enter the equipped sight from both camera modes.")
                    }
                    if turn == 359, let optic = frame.optic {
                        require(abs(frame.fieldOfView - optic.fieldOfView) < 0.01, "Sight zoom never settled.")
                        if let mount = optic.mount {
                            for kick: Float in [0, 0.5, 1] {
                                let local = SIMD3(0, mount.height, mount.rearZ)
                                let rear = local * 0.56 + mount.cameraOffset(scale: 0.56, recoil: kick)
                                require(rear.x == 0 && abs(rear.y) < 0.00001 && rear.z < -0.065,
                                        "Recoil moved the 3D opening off axis or through the camera.")
                            }
                        }
                    }
                }
                actor.reload = 0.5
                let reload = rig.update(arena: simulation.arena, subject: actor, pitch: 0, aiming: true,
                                        preferFirstPerson: fps, delta: 1.0 / 30)
                require(reload.optic == nil && reload.firstPerson == fps, "Reload left the wrong camera active.")
                actor.reload = 0
                let ready = rig.update(arena: simulation.arena, subject: actor, pitch: 0, aiming: true,
                                       preferFirstPerson: fps, delta: 1.0 / 30)
                require(ready.optic == weapon.optic, "The selected sight did not return after reloading.")
            }
        }
    }

    static func fireDragAndPosture() {
        var input = TouchInput()
        input.movement = Point(0, -1)
        input.fire(true)
        input.drag(Point(4, 10), sensitivity: 1, aiming: false, onFireButton: true)

        let simulation = Simulation(config: .init(mode: .training), seed: 48)
        let initial = simulation.state.pitch
        let initialTime = simulation.state.elapsed
        simulation.applyLook(input.takeLook())
        require(simulation.state.pitch < initial && simulation.player.yaw > 0,
                "Dragging the held fire button did not lower and turn the aim.")
        require(simulation.state.elapsed == initialTime && input.takeLook() == .zero,
                "Look input advanced physics or was consumed twice.")
        let heldControls = input.takeControls()
        require(heldControls.fire && heldControls.move == Point(0, -1), "Fire drag interrupted fire or the joystick.")
        let ammo = simulation.player.slots[simulation.player.selected].ammo
        simulation.update(1.0 / 30, controls: heldControls)
        require(simulation.player.slots[simulation.player.selected].ammo == ammo - 1 && simulation.state.pitch < initial,
                "A downward drag could not compensate for a rifle shot's recoil.")
        require(input.takeControls().fire, "Holding the button stopped automatic fire.")
        input.fire(false)
        require(!input.takeControls().fire, "Fire did not stop when the touch ended.")
        input.fire(true)
        input.fire(false)
        require(input.takeControls().fire && !input.takeControls().fire, "A short tap should fire exactly once.")

        advance(simulation, frames: 1)
        var motion = HumanoidMotion()
        let timestep: Float = 1.0 / 30
        let standing = motion.sample(simulation.player, delta: timestep)
        simulation.perform(.crouch)
        var crouched = standing
        for _ in 0..<15 { crouched = motion.sample(simulation.player, delta: timestep) }
        require(crouched.crouch == 1 && crouched.hipsHeight < standing.hipsHeight - 0.20,
                "Crouch did not bend the legs and lower the pelvis.")
        require(abs(crouched.left.thigh + crouched.left.knee + crouched.left.ankle) < 0.001,
                "The planted boot tilted off the floor during crouch.")

        simulation.perform(.prone)
        var prone = crouched
        var usedHandSupport = false
        for _ in 0..<15 {
            prone = motion.sample(simulation.player, delta: timestep)
            usedHandSupport = usedHandSupport || prone.bracing > 0.40
        }
        require(prone.prone == 1 && prone.hipsHeight < 0.25 && prone.bodyTilt < -1.40 && usedHandSupport,
                "Prone did not lower through a braced transition.")

        simulation.perform(.prone)
        for _ in 0..<15 { _ = motion.sample(simulation.player, delta: timestep) }
        simulation.perform(.jump)
        let launched = motion.sample(simulation.player, delta: timestep)
        simulation.perform(.prone)
        require(simulation.player.stance == .standing, "The player entered prone during takeoff.")
        var apex = launched
        for _ in 0..<8 {
            advance(simulation, frames: 1)
            apex = motion.sample(simulation.player, delta: timestep)
        }
        require(simulation.player.altitude > 0.50 && apex.left.knee < launched.left.knee - 0.40,
                "Jump did not tuck its knees near the apex.")
        var landing = apex
        for _ in 0..<14 {
            advance(simulation, frames: 1)
            landing = motion.sample(simulation.player, delta: timestep)
        }
        require(simulation.player.grounded && landing.hipsHeight < standing.hipsHeight - 0.060,
                "The landing pose did not absorb contact through the knees.")
        for _ in 0..<12 { landing = motion.sample(simulation.player, delta: timestep) }
        require(abs(landing.hipsHeight - standing.hipsHeight) < 0.006,
                "The landing pose did not return to standing.")
    }

    static func centeredSightAndWeaponMotion() throws {
        let simulation = Simulation(config: .init(mode: .training), seed: 94)
        simulation.state.actors[0].position = .zero
        simulation.state.actors[0].yaw = 0
        simulation.state.actors[0].slots.append(WeaponSlot(.rifle))
        simulation.state.actors[0].selected = simulation.player.slots.count - 1
        simulation.state.pitch = 0
        for index in simulation.state.actors.indices.dropFirst() {
            simulation.state.actors[index].health = 0
        }
        simulation.state.actors[1].health = 100
        simulation.state.actors[1].position = Point(0.48, -5)
        var rig = MatchCamera()
        let shoulder = rig.update(arena: simulation.arena, subject: simulation.player, pitch: 0, aiming: false,
                                  preferFirstPerson: false, delta: 0)
        simulation.perform(.aim, sight: shoulder.sight)
        let optic = rig.update(arena: simulation.arena, subject: simulation.player, pitch: 0, aiming: true,
                               preferFirstPerson: false, delta: 1.0 / 60)
        let point = shoulder.position + shoulder.sight.direction * (shoulder.position.z + 5)
        let toPoint = point - optic.position
        require(abs(toPoint.x + toPoint.z * optic.sight.direction.x / -optic.sight.direction.z) < 0.001 &&
                abs(toPoint.y + toPoint.z * optic.sight.direction.y / -optic.sight.direction.z) < 0.001,
                "Opening the sight lost the point under the shoulder reticle.")
        let saved = try JSONEncoder().encode(simulation.state)
        let resumed = Simulation(snapshot: try JSONDecoder().decode(MatchState.self, from: saved))
        var resumedRig = MatchCamera()
        let reopened = resumedRig.update(arena: resumed.arena, subject: resumed.player, pitch: resumed.state.pitch,
                                         aiming: resumed.state.aiming, preferFirstPerson: false, delta: 0)
        require(reopened.sight.direction == optic.sight.direction && reopened.optic == .tube,
                "Saving a match with an open optic changed the aim.")
        resumed.applyLook(Point(0, 2))
        resumed.applyLook(Point(0, -0.01))
        require(abs(resumed.state.pitch + resumed.player.viewOffset.y - 0.61) < 0.0001,
                "Scope correction introduced a dead zone at the upper pitch limit.")
        simulation.fire(0, pitch: 0, camera: ShotCameraRequest(rig: rig, firstPerson: false))
        require(simulation.state.actors[1].health < 100, "The aimed TPS shot missed the target under the centered reticle.")
        guard case let .shot(fired)? = simulation.events.last else {
            require(false, "The shot did not emit its presentation event.")
            return
        }
        require(fired.direction.x > 0.03 && fired.traces.count == 1 &&
                abs(fired.direction.x - optic.sight.direction.x) < 0.0001 &&
                abs(fired.direction.y - optic.sight.direction.y) < 0.0001,
                "The shot did not converge from the player to the camera's target.")
        simulation.perform(.aim)
        require(simulation.player.sightOffset == nil, "Leaving an optic kept the shoulder correction.")
        let restored = rig.update(arena: simulation.arena, subject: simulation.player, pitch: 0, aiming: false,
                                  preferFirstPerson: false, delta: 1.0 / 60)
        require(restored.sight.direction == shoulder.sight.direction && restored.position == shoulder.position,
                "Toggling a sight introduced residual camera movement.")

        let wall = simulation.arena.cover[0]
        let eye = SIMD3(wall.position.x, Float(1.4), wall.position.y + wall.halfSize.y + 0.60)
        let shoulderView = CameraSight(position: eye + SIMD3(wall.halfSize.x + 0.56, 0.10, 2.3),
                                        direction: SIMD3(0, 0, -1))
        let covered = simulation.centeredAim(from: eye, through: shoulderView, weapon: .rifle)
        require(covered.blocked, "An angled camera supplied an unobstructed shot through solid cover.")

        for weapon in Weapon.allCases {
            let ready = WeaponMotion.sample(weapon, reload: 0, sinceShot: 2)
            let recoil = WeaponMotion.sample(weapon, reload: 0, sinceShot: 0.02)
            require(ready.recoil == 0 && ready.magazineVisible && ready.tilt == 0 && recoil.recoil > 0.50,
                    "The weapon pose did not reset or produce its recoil.")
            if weapon.stats.reload > 0 {
                let mid = WeaponMotion.sample(weapon, reload: weapon.stats.reload * 0.54, sinceShot: 2)
                require(mid.dip > 0.14 && mid.tilt < -0.20, "Reload never lowers the selected weapon.")
                if weapon == .rifle || weapon == .pistol || weapon == .smg {
                    let seat = WeaponMotion.sample(weapon, reload: weapon.stats.reload * 0.34, sinceShot: 2)
                    require(!mid.magazineVisible && seat.magazineVisible && seat.magazine < 0.9,
                            "The staged magazine did not release and return.")
                }
            }
        }

        simulation.events.removeAll()
        simulation.state.actors[0].cooldown = 0
        simulation.state.actors[0].slots.append(WeaponSlot(.shotgun))
        simulation.state.actors[0].selected = simulation.player.slots.count - 1
        simulation.fire(0, pitch: 0)
        let buckshot = simulation.events.compactMap { event -> ShotVisual? in
            if case let .shot(shot) = event { return shot }
            return nil
        }
        require(buckshot.count == 1 && buckshot[0].traces.count == 3,
                "A shotgun trigger must emit a single animation and sound event with several impacts.")
    }

    static func scopeAndAudio() {
        let simulation = Simulation(config: .init(mode: .training), seed: 56)
        var actor = simulation.player
        actor.slots.append(.init(.sniper))
        actor.selected = actor.slots.count - 1
        actor.position = .zero
        actor.yaw = 0
        let eye = SIMD3(actor.position.x, actor.eye, actor.position.y)
        var rig = MatchCamera()
        let plain = rig.update(arena: simulation.arena, subject: actor, pitch: 0.12, aiming: false,
                               preferFirstPerson: false, delta: 1.0 / 30)
        var aimed = rig.update(arena: simulation.arena, subject: actor, pitch: 0.12, aiming: true,
                               preferFirstPerson: false, delta: 1.0 / 30)
        require(aimed.optic == .scope && aimed.firstPerson && aimed.hideFollowedBody && aimed.position == eye,
                "TPS sniper zoom did not enter an eye-anchored optical view.")
        require(aimed.fieldOfView > 20.5 && aimed.fieldOfView < plain.fieldOfView,
                "Sniper zoom did not transition toward the optical field of view.")
        for _ in 0..<20 {
            aimed = rig.update(arena: simulation.arena, subject: actor, pitch: 0.12, aiming: true,
                               preferFirstPerson: false, delta: 1.0 / 30)
        }
        let direction = aimed.sight.direction
        require(abs(direction.y - sin(0.12)) < 0.0001 && abs(aimed.fieldOfView - 20.5) < 0.01,
                "The scope center moved away from the actual shot axis.")

        var input = TouchInput()
        input.drag(Point(6, 8), sensitivity: 1, aiming: true, onFireButton: false)
        let aimDrag = input.takeLook()
        input.drag(Point(6, 8), sensitivity: 1, aiming: true, optic: .scope, onFireButton: true)
        let scopeDrag = input.takeLook()
        require(scopeDrag.x < aimDrag.x && scopeDrag.y < 0, "Scoped touch precision or downward fire drag failed.")

        actor.reload = 0.5
        let reloading = rig.update(arena: simulation.arena, subject: actor, pitch: 0.12, aiming: true,
                                   preferFirstPerson: false, delta: 1.0 / 30)
        require(reloading.optic == nil && !reloading.firstPerson, "Reload did not restore the selected TPS camera.")

        let right = ShotAcoustics.mix(origin: eye + SIMD3(17, 0, 0), listener: actor, local: false, occluded: false)
        let left = ShotAcoustics.mix(origin: eye + SIMD3(-17, 0, 0), listener: actor, local: false, occluded: true)
        let remote = ShotAcoustics.mix(origin: eye + SIMD3(77, 0, 0), listener: actor, local: false, occluded: false)
        let local = ShotAcoustics.mix(origin: eye, listener: actor, local: true, occluded: false)
        require(right!.pan > 0.8 && left!.pan < -0.8 && left!.distant && !right!.distant,
                "Weapon audio did not pan or muffle according to the camera-relative shot.")
        require(local!.pan == 0 && local!.gain > right!.gain && remote!.distant && remote!.gain < right!.gain,
                "Distant weapon effects did not decay with distance.")
        require(ShotAcoustics.mix(origin: eye + SIMD3(0, 0, 125), listener: actor, local: false, occluded: false) == nil,
                "Out-of-range weapon audio was not culled.")
    }

    static func adaptiveRendering() {
        var budget = UltraFrameBudget()
        require(budget.drawable(for: CGSize(width: 1600, height: 900)) == CGSize(width: 3840, height: 2160),
                "Full-width Ultra should reach 4K for 16:9.")
        let wide = CGSize(width: 852, height: 393)
        let uhd = budget.drawable(for: wide)
        require(uhd.width == 3840 && abs(uhd.width / uhd.height - wide.width / wide.height) < 0.002,
                "Ultra altered the device's viewport aspect ratio.")
        for frame in 0..<34 {
            let time = Double(frame) / 30
            budget.completed(cost: 0.039, at: time)
            if frame.isMultiple(of: 3) { budget.missedFrame(at: time) }
        }
        let reduced = budget.width
        require(reduced < 3840 && reduced >= 1920 && budget.reduced, "Sustained render stalls did not lower the drawable.")
        for frame in 34..<85 { budget.completed(cost: 0.017, at: Double(frame) / 30) }
        require(budget.width == reduced, "Ultra increased resolution without sustained headroom.")
        for frame in 85..<500 { budget.completed(cost: 0.017, at: Double(frame) / 30) }
        require(budget.width > reduced && budget.width <= 3840, "Ultra did not recover resolution after idle load.")
        budget.interrupt()
        require(budget.drawable(for: .zero) == .zero, "An empty drawable should not trigger a render.")
    }

    static func crowdedLanding() {
        let game = Simulation(config: MatchConfig(difficulty: .veteran), seed: 478)
        let weapons: [Weapon] = [.smg, .rifle, .shotgun, .pistol]
        // Keep everyone fighting for the full stress test, even at close range.
        for index in game.state.actors.indices {
            let point = facing(Float(index) * .pi / 8) * 8
            game.state.actors[index].position = point
            game.state.actors[index].altitude = 1.5
            game.state.actors[index].health = 5000
            game.state.actors[index].slots.append(WeaponSlot(weapons[index % weapons.count]))
            game.state.actors[index].selected = 1
            game.state.actors[index].yaw = atan2(-point.x, point.y)
        }
        let step: Float = 1.0 / 30
        var rig = MatchCamera()
        var budget = CombatBudget()
        var clocks = Array(repeating: PoseClock(), count: game.state.actors.count)
        var shots = 0, samples = 0, playerFrames = 0, busyFrames = 0
        var recent = Array(repeating: Float(-10), count: clocks.count)
        for _ in 0..<300 {
            game.update(step, controls: Controls(fire: true))
            let time = game.state.elapsed
            let viewer = game.player
            budget.update(actors: game.state.actors, viewer: viewer, events: game.events,
                          time: time, delta: step, targetFPS: 30)
            if budget.busy { busyFrames += 1 }
            let frame = rig.update(arena: game.arena, subject: viewer, pitch: game.state.pitch,
                                   aiming: false, preferFirstPerson: false, delta: step)
            let view = CombatView(frame: frame, aspect: 2.16, busy: budget.busy)
            for event in game.events {
                if case let .shot(shot) = event {
                    shots += 1
                    recent[shot.actor] = time
                }
            }
            for actor in game.state.actors {
                guard let distance = view.actorDistance(actor, viewer: viewer) else {
                    clocks[actor.id] = PoseClock()
                    continue
                }
                let sampled = clocks[actor.id].sample(at: time, rate: view.poseRate(distance: distance),
                                                      id: actor.id, force: recent[actor.id] > time - 0.034)
                if sampled != nil {
                    samples += 1
                    if actor.id == viewer.id { playerFrames += 1 }
                }
            }
            game.events.removeAll(keepingCapacity: true)
        }
        let total = 300 * game.state.actors.count
        print("Crowded landing: \(shots) shots, \(samples)/\(total) pose samples, \(playerFrames) local frames.")
        require(shots > 200 && game.state.actors.count == 16 && game.state.actors.allSatisfy { !$0.parachute && $0.alive },
                "Crowded landing did not sustain all 16 actors in combat.")
        require(playerFrames == 300 && busyFrames > 200 && samples < total * 9 / 10 && !budget.slow,
                "Crowded combat skipped the player, failed to shed distant work or misread normal frame intervals.")

        let player = game.player
        var one = [player]
        for index in 0..<240 {
            budget.update(actors: one, viewer: player, events: [], time: 11 + Float(index) * step, delta: step, targetFPS: 30)
        }
        require(!budget.busy, "Combat graphics never recovered after the crowd dispersed.")
        for index in 0..<3 {
            budget.update(actors: one, viewer: player, events: [], time: 20 + Float(index) * step, delta: step, targetFPS: 60)
        }
        require(budget.slow && budget.busy, "Repeated late frames at 60 FPS did not reduce graphics load.")
        budget.update(actors: one, viewer: player, events: [], time: 26, delta: step / 2, targetFPS: 60)
        require(!budget.slow && !budget.busy, "Steady delivery did not restore graphics quality.")

        var viewer = player
        viewer.position = .zero
        viewer.yaw = 0
        viewer.slots[viewer.selected] = WeaponSlot(.sniper)
        let frame = rig.update(arena: game.arena, subject: viewer, pitch: 0, aiming: false,
                               preferFirstPerson: false, delta: step)
        let wide = CombatView(frame: frame, aspect: 2.16, busy: true)
        let shot = ShotVisual(actor: 1, weapon: .rifle, origin: .zero, direction: SIMD3(0, 0, -1), traces: [])
        one.append(game.state.actors[1])
        budget.update(actors: one, viewer: player, events: Array(repeating: .shot(shot), count: 5),
                      time: 27, delta: step, targetFPS: 30)
        require(budget.busy, "A sudden burst did not activate the combat budget.")
        var remote = game.state.actors[1]
        remote.position = Point(0, 38)
        require(wide.actorDistance(remote, viewer: viewer) == nil, "A distant actor behind the camera was animated.")
        remote.position = Point(0, -38)
        var scopeRig = MatchCamera()
        let zoom = scopeRig.update(arena: game.arena, subject: viewer, pitch: 0, aiming: true,
                                   preferFirstPerson: false, delta: step)
        let scoped = CombatView(frame: zoom, aspect: 2.16, busy: true)
        require(wide.actorDistance(remote, viewer: viewer)! > 32 && scoped.actorDistance(remote, viewer: viewer)! < 23,
                "A visible sniper target did not regain detail.")
        var ultra = UltraFrameBudget()
        for tick in 0..<240 {
            let now = Double(tick) / 30
            ultra.prepareForCombat(at: now)
            ultra.completed(cost: 0.012, at: now)
        }
        require(ultra.width == 3072, "Ultra kept resizing during a sustained fight.")
        for tick in 240..<550 { ultra.completed(cost: 0.012, at: Double(tick) / 30) }
        require(ultra.width == 3840, "Ultra did not restore full resolution after combat.")
    }

    static func coverEquivalence() {
        var rng = MatchRandom(seed: 478)
        for id in ArenaID.allCases {
            let arena = Arena(id)
            for i in 0..<3000 {
                let from = SIMD3(rng.value(-90, 90), rng.value(0.2, 5), rng.value(-90, 90))
                let yaw = i.isMultiple(of: 10) ? 0 : rng.value(-.pi, .pi)
                let pitch = rng.value(-0.4, 0.4)
                let dir = SIMD3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
                let limit = rng.value(0.1, 145)
                var nearest = dir.y < -0.0001 ? min(limit, -from.y / dir.y) : limit
                for cover in arena.cover {
                    if let hit = cover.intersection(start: from, direction: dir, limit: nearest) { nearest = hit }
                }
                require(arena.obstruction(from: from, direction: dir, limit: limit) == nearest,
                        "The fast cover rejection changed a shot or line of sight.")
            }
        }
    }

    static func modes() {
        for arena in ArenaID.allCases {
            for mode in PlayMode.allCases {
                let simulation = Simulation(config: .init(mode: mode, arena: arena), seed: 493)
                advance(simulation, frames: 250)
                require(simulation.state.actors.count == 1 + mode.allies + mode.opponents, "Wrong roster for \(mode).")
                require(simulation.state.actors.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite }, "Invalid actor position.")
            }
        }

        let team = Simulation(config: .init(mode: .deathmatch), seed: 55)
        team.state.actors[0].health = 0
        team.state.actors[0].respawn = 0.03
        advance(team, frames: 1)
        require(team.player.alive && team.player.equipped == .rifle, "Team Deathmatch player did not respawn.")
        team.state.blueScore = Simulation.targetScore
        advance(team, frames: 1)
        require(team.state.outcome == .victory, "Team Deathmatch did not end at the target score.")

        let AI = Simulation(config: .init(mode: .deathmatch, difficulty: .veteran), seed: 91)
        AI.state.actors[1].position = .zero
        AI.state.actors[4].position = Point(0, -6)
        AI.state.actors[4].health = 10
        advance(AI, frames: 230)
        require(AI.state.actors.dropFirst().contains { $0.kills > 0 }, "Opposing bots never eliminated one another.")
    }
}
