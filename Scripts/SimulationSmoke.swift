import Foundation

@main
struct SimulationSmoke {
    static func main() throws {
        try movementLootAndResume()
        try combatAndZone()
        modes()
        cameraAndLandscape()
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
            require(fps.focus.x == fps.position.x && fps.focus.y == fps.position.y && fps.focus.z < fps.position.z,
                    "FPS aim diverged from the simulation ray.")
            player.yaw = .pi
            let tps = camera.update(arena: arena, subject: player, pitch: 0, aiming: true,
                                    preferFirstPerson: false, delta: 0)
            require(abs(tps.focus.z - wall) < 0.01, "TPS crosshair did not converge on the nearby wall.")

            player.parachute = true
            player.altitude = 32
            let canopy = camera.update(arena: arena, subject: player, pitch: 0, aiming: false,
                                       preferFirstPerson: true, delta: 1.0 / 30)
            require(!canopy.firstPerson && canopy.focus.y < player.eye, "Parachute camera did not look toward the ground.")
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
