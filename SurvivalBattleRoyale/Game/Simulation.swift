import Foundation

final class Simulation {
    static let targetScore = 20
    static let deathmatchTime: Float = 300
    let arena: Arena
    var state: MatchState
    var events: [GameEvent] = []

    init(config: MatchConfig, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        let arena = Arena(config.arena)
        self.arena = arena
        var random = MatchRandom(seed: seed)
        let playerSpawn = arena.openPoint(config.mode == .deathmatch ? Point(-20, 9) : Point(0, 22))
        var player = Actor(id: 0, team: 0, outfit: config.outfit, position: playerSpawn, spawn: playerSpawn)
        player.altitude = config.mode.battleRoyale ? 39 : 0
        player.parachute = config.mode.battleRoyale
        if !config.mode.battleRoyale {
            player.slots.append(WeaponSlot(.rifle))
            player.selected = 1
        }
        if config.mode == .deathmatch { player.medkits = 1 }
        var actors = [player]
        let outfits = Outfit.allCases
        for index in 1...(config.mode.allies + config.mode.opponents) {
            let ally = index <= config.mode.allies
            let enemyNumber = index - config.mode.allies - 1
            let team = ally ? 0 : config.mode == .deathmatch ? 1 : 1 + enemyNumber / config.mode.teamSize
            let requested: Point
            if config.mode == .deathmatch {
                let flank: Float = ally ? -22 : 24
                requested = Point(flank, Float(index % 4) * 6 - 9)
            } else if ally {
                requested = playerSpawn + Point(Float(index) * 2.8, 3)
            } else if config.mode == .training {
                requested = Point(Float(index) * 6 - 14, -5)
            } else {
                let site = arena.sites[enemyNumber / config.mode.teamSize % arena.sites.count]
                let slot = Float(enemyNumber % config.mode.teamSize) - 1
                requested = site + Point(slot * 4 + random.value(-3, 3), random.value(-4, 4))
            }
            let spawn = arena.openPoint(requested)
            var actor = Actor(id: index, team: team, outfit: outfits[index % outfits.count], position: spawn, spawn: spawn)
            actor.parachute = config.mode.battleRoyale
            actor.altitude = actor.parachute ? random.value(24, 41) : 0
            actor.yaw = random.value(-.pi, .pi)
            actor.botThink = random.value(0, 0.3)
            if config.mode == .deathmatch {
                let weapons: [Weapon] = [.rifle, .smg, .shotgun]
                actor.slots.append(WeaponSlot(weapons[index % weapons.count]))
                actor.selected = 1
            }
            actors.append(actor)
        }

        var drops: [Drop] = []
        func add(_ position: Point, _ item: Item) {
            drops.append(Drop(id: drops.count, position: arena.openPoint(position), item: item))
        }
        let kits: [Item] = [.weapon(.rifle), .weapon(.sniper), .weapon(.smg), .weapon(.shotgun),
                            .weapon(.pistol), .weapon(.grenade), .ammo, .armor, .medkit]
        if config.mode == .training {
            for (index, item) in kits.enumerated() {
                add(playerSpawn + Point(Float(index % 5) * 2.4 - 4.8, Float(index / 5) * 3 - 4), item)
            }
        } else {
            add(playerSpawn + Point(0, -4), .weapon(.pistol))
            add(playerSpawn + Point(3, -5), .ammo)
            add(playerSpawn + Point(-4, -4), .medkit)
        }
        for (index, site) in arena.sites.enumerated() {
            let primary: Item = .weapon(Weapon.allCases[index % 6])
            add(site + Point(0, -1), primary)
            add(site + Point(-2.5, 3), kits[(index + 3) % 6])
            add(site + Point(3.5, 3), .armor)
            add(site + Point(1, 6), .medkit)
            add(site + Point(-3, -5), .ammo)
        }
        for _ in 0..<21 {
            let point = Point(random.value(-74, 74), random.value(-74, 74))
            add(point, kits[Int.random(in: 0..<kits.count, using: &random)])
        }
        state = MatchState(id: UUID(), config: config, seed: seed, random: random, actors: actors, drops: drops)
    }

    init(snapshot: MatchState) {
        state = snapshot
        arena = Arena(snapshot.config.arena)
    }

    var player: Actor { state.actors[0] }

    var nearby: Drop? {
        guard player.alive, !player.parachute else { return nil }
        return closestDrop(to: player.position, within: 3.1)
    }

    func closestDrop(to position: Point, within range: Float, filter: (Item) -> Bool = { _ in true }) -> Drop? {
        var best: Drop?
        var distance = range
        for drop in state.drops where filter(drop.item) {
            let next = magnitude(drop.position - position)
            if next < distance {
                best = drop
                distance = next
            }
        }
        return best
    }

    func update(_ delta: Float, controls: Controls) {
        guard state.outcome == nil else { return }
        state.elapsed += delta
        if state.config.mode.battleRoyale { state.zone.update(delta) }

        for index in state.actors.indices {
            advanceActor(index, delta)
            guard state.actors[index].alive else { continue }
            if index == 0 {
                updatePlayer(delta, controls)
            } else {
                updateBot(index, delta)
            }
            let actor = state.actors[index]
            if state.config.mode.battleRoyale,
               !actor.parachute,
               magnitude(actor.position - state.zone.center) > state.zone.radius {
                hurt(index, amount: delta * (2.8 + Float(state.zone.stage) * 1.65), owner: nil, ignoresArmor: true)
            }
        }
        updateNovas(delta)
        resolveMatch()
    }

    func perform(_ action: MatchAction, sight: CameraSight? = nil) {
        guard player.alive, state.outcome == nil else { return }
        if player.parachute {
            if action == .jump { state.actors[0].verticalSpeed = -13 }
            return
        }
        switch action {
        case .aim:
            state.aiming.toggle()
            let correction = state.aiming ? shoulderCorrection(through: sight) : nil
            state.actors[0].sightOffset = correction
        case .jump:
            guard player.grounded, player.stance != .prone else { return }
            state.actors[0].stance = .standing
            state.actors[0].verticalSpeed = 5.3
        case .crouch:
            guard player.grounded else { return }
            state.actors[0].stance = player.stance == .crouching ? .standing : .crouching
        case .prone:
            guard player.grounded else { return }
            state.actors[0].stance = player.stance == .prone ? .standing : .prone
        case .reload: startReload(0)
        case .swap:
            state.actors[0].selected = (player.selected + 1) % player.slots.count
            state.actors[0].reload = 0
            if !player.equipped.firearm { state.actors[0].sightOffset = nil }
        case .interact:
            if let nearby { collect(nearby, actor: 0) }
        case .heal:
            if player.medkits > 0 && player.health < 100 {
                state.actors[0].medkits -= 1
                state.actors[0].health = min(100, player.health + 48)
                events.append(.pickup)
            }
        }
    }

    // Resolve shoulder parallax just once on entering the sight. Keep the
    // resulting angles, never the target, so there is no automatic tracking.
    private func shoulderCorrection(through sight: CameraSight?) -> Point? {
        guard let sight, player.equipped.firearm else { return nil }
        let eye = SIMD3(player.position.x, player.eye, player.position.y)
        let aim = centeredAim(from: eye, through: sight, weapon: player.equipped)
        guard !aim.blocked else { return nil }
        let yaw = atan2(aim.direction.x, -aim.direction.z) - player.yaw
        let pitch = asin(bounded(aim.direction.y, -1, 1)) - state.pitch
        return Point(atan2(sin(yaw), cos(yaw)), pitch)
    }

    func applyLook(_ change: Point) {
        guard change != .zero, player.alive, state.outcome == nil else { return }
        state.actors[0].yaw = (player.yaw + change.x).truncatingRemainder(dividingBy: .pi * 2)
        adjustPitch(by: change.y)
    }

    private func adjustPitch(by amount: Float) {
        let next = state.pitch + amount
        state.pitch = bounded(next, -0.85, 0.62)
        guard player.viewOffset.y != 0 else { return }
        // Trim correction at the pitch stops so reversing a swipe responds immediately.
        let visible = next + player.viewOffset.y
        if next != state.pitch || visible < -0.85 || visible > 0.62 {
            let correction = bounded(visible, -0.85, 0.62) - state.pitch
            state.actors[0].sightOffset?.y = correction
        }
    }

    private func updatePlayer(_ delta: Float, _ controls: Controls) {
        applyLook(controls.look)
        var actor = player
        let forward = facing(actor.viewYaw)
        let right = Point(-forward.y, forward.x)
        let movement = right * controls.move.x - forward * controls.move.y
        let speed: Float = actor.parachute ? 10.5 : actor.stance.speed * (state.aiming ? 0.68 : 1)
        actor.moving = magnitude(movement) > 0.04
        actor.position = arena.move(from: actor.position, by: movement * speed * delta, height: actor.altitude)
        state.actors[0] = actor
        if controls.fire && !actor.parachute {
            fire(0, pitch: state.pitch, camera: controls.shotCamera)
        }
    }

    private func advanceActor(_ index: Int, _ delta: Float) {
        var actor = state.actors[index]
        if !actor.alive {
            if state.config.mode.hasRespawns {
                actor.respawn -= delta
                if actor.respawn <= 0 {
                    actor = Actor(id: actor.id, team: actor.team, outfit: actor.outfit, position: actor.spawn, spawn: actor.spawn, kills: actor.kills)
                    if index == 0 || state.config.mode == .deathmatch {
                        actor.slots.append(WeaponSlot(.rifle))
                        actor.selected = 1
                    }
                    if index == 0 { state.aiming = false }
                }
                state.actors[index] = actor
            }
            return
        }
        actor.cooldown = max(0, actor.cooldown - delta)
        if actor.reload > 0 {
            actor.reload = max(0, actor.reload - delta)
            if actor.reload == 0 {
                let slot = actor.selected
                let count = min(actor.slots[slot].reserve, actor.equipped.stats.capacity - actor.slots[slot].ammo)
                actor.slots[slot].ammo += count
                actor.slots[slot].reserve -= count
            }
        }
        if actor.parachute || actor.altitude > 0 || actor.verticalSpeed > 0 {
            if actor.parachute {
                actor.verticalSpeed = min(-6.0, actor.verticalSpeed)
            } else {
                actor.verticalSpeed -= delta * 17.5
            }
            let nextAltitude = actor.altitude + actor.verticalSpeed * delta
            if actor.verticalSpeed < 0 && !arena.isOpen(actor.position, height: max(0, nextAltitude)) {
                if actor.parachute {
                    actor.position = arena.openPoint(actor.position)
                } else {
                    actor.verticalSpeed = 0
                    state.actors[index] = actor
                    return
                }
            }
            actor.altitude = max(0, nextAltitude)
            if actor.altitude == 0 {
                actor.verticalSpeed = 0
                actor.parachute = false
            }
        }
        state.actors[index] = actor
    }

    func collect(_ drop: Drop, actor index: Int) {
        guard let dropIndex = state.drops.firstIndex(where: { $0.id == drop.id }) else { return }
        var actor = state.actors[index]
        switch drop.item {
        case .ammo:
            guard actor.slots.contains(where: { $0.weapon != .melee }) else { return }
            for slot in actor.slots.indices where actor.slots[slot].weapon != .melee {
                let supply = actor.slots[slot].weapon.stats.reserve
                actor.slots[slot].reserve = min(supply * 3, actor.slots[slot].reserve + max(2, supply / 2))
            }
        case .armor:
            guard actor.armor < 75 else { return }
            actor.armor = min(75, actor.armor + 55)
        case .medkit:
            guard actor.medkits < 5 else { return }
            actor.medkits += 1
        case let .weapon(weapon):
            if let existing = actor.slots.firstIndex(where: { $0.weapon == weapon }) {
                let supply = weapon.stats.reserve
                actor.slots[existing].reserve = min(supply * 3, actor.slots[existing].reserve + supply)
                actor.selected = existing
            } else if actor.slots.count < 3 {
                actor.slots.append(WeaponSlot(weapon))
                actor.selected = actor.slots.count - 1
            } else {
                let slot = max(1, actor.selected)
                let previous = actor.slots[slot].weapon
                actor.slots[slot] = WeaponSlot(weapon)
                actor.selected = slot
                if index == 0 && state.config.mode != .training {
                    state.drops.append(Drop(id: state.nextID, position: drop.position, item: .weapon(previous)))
                    state.nextID += 1
                }
            }
            actor.reload = 0
            if !actor.equipped.firearm { actor.sightOffset = nil }
        }
        state.actors[index] = actor
        if state.config.mode != .training { state.drops.remove(at: dropIndex) }
        if index == 0 { events.append(.pickup) }
    }

    func startReload(_ index: Int) {
        let actor = state.actors[index]
        let slot = actor.slots[actor.selected]
        guard actor.reload == 0, slot.ammo < slot.weapon.stats.capacity, slot.reserve > 0 else { return }
        state.actors[index].reload = slot.weapon.stats.reload
        events.append(.reload(index, slot.weapon))
    }

    func centeredAim(from eye: SIMD3<Float>, through sight: CameraSight, weapon: Weapon)
        -> (direction: SIMD3<Float>, blocked: Bool) {
        let offset = eye - sight.position
        let reach = weapon.stats.reach + max(0, shotDot(offset, sight.direction))
        let surface = arena.obstruction(from: sight.position, direction: sight.direction, limit: reach)
        let target = rayImpact(from: sight.position, direction: sight.direction, distance: surface,
                               owner: 0, melee: false).distance
        let delta = sight.position + sight.direction * target - eye
        guard shotDot(delta, sight.direction) > 0.22 else { return (sight.direction, true) }
        let length = sqrt(shotDot(delta, delta))
        let direction = delta / length
        let path = arena.obstruction(from: eye, direction: direction, limit: length)
        return (direction, path < length - 0.045 || (surface < reach && target == surface && length < 2.6))
    }

    private func shotDot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    func fire(_ index: Int, pitch: Float, camera: ShotCameraRequest? = nil) {
        let actor = state.actors[index]
        let weapon = actor.equipped
        let stats = weapon.stats
        guard actor.cooldown == 0, actor.reload == 0 else { return }
        if weapon != .melee && actor.slots[actor.selected].ammo <= 0 {
            startReload(index)
            return
        }

        if weapon != .melee { state.actors[index].slots[actor.selected].ammo -= 1 }
        state.actors[index].cooldown = stats.interval * (index == 0 ? 1 : state.config.difficulty.cadence)
        let direction = facing(actor.yaw)
        let from = SIMD3(actor.position.x, actor.eye, actor.position.y)

        if weapon == .grenade {
            let target = arena.clamp(actor.position + direction * stats.reach * bounded(0.69 + pitch, 0.25, 1))
            state.novas.append(Nova(id: state.nextID, owner: index, origin: actor.position, target: target))
            state.nextID += 1
            events.append(.shot(ShotVisual(actor: index, weapon: weapon, origin: from,
                                          direction: SIMD3(direction.x, 0, direction.y), traces: [])))
            return
        }

        var yaw = actor.yaw
        var elevation = pitch
        if index == 0, weapon.firearm, let camera {
            var rig = camera.rig
            let frame = rig.update(arena: arena, subject: actor, pitch: pitch, aiming: state.aiming,
                                   preferFirstPerson: camera.firstPerson, delta: 0)
            let aim = centeredAim(from: from, through: frame.sight, weapon: weapon).direction
            yaw = atan2(aim.x, -aim.z)
            elevation = asin(bounded(aim.y, -1, 1))
        }

        let focus: Float = index == 0 && state.aiming ? 0.46 : 1
        var traces: [ShotTrace] = []
        let spread = stats.spread * focus + (index == 0 || weapon == .melee ? 0 : state.config.difficulty.error)
        for pellet in 0..<stats.pellets {
            let angle = yaw + state.random.value(-spread, spread)
            let forward = facing(angle)
            let vertical = elevation + state.random.value(-spread * 0.6, spread * 0.6)
            let ray = SIMD3(forward.x * cos(vertical), sin(vertical), forward.y * cos(vertical))
            let blocked = arena.obstruction(from: from, direction: ray, limit: stats.reach)
            let impact = rayImpact(from: from, direction: ray, distance: blocked, owner: index, melee: weapon == .melee)
            let end = from + ray * impact.distance
            if let victim = impact.actor {
                let scale: Float = index == 0 ? 1 : state.config.difficulty.damage
                let falloff: Float = weapon == .shotgun ? max(0.34, 1 - impact.distance / 39) : 1
                hurt(victim, amount: stats.damage * falloff * scale, owner: index)
            }
            if pellet < 3 {
                let contact: ShotContact = impact.actor != nil ? .actor : blocked < stats.reach ? .surface : .air
                traces.append(ShotTrace(end: end, contact: contact))
            }
        }
        let heading = facing(yaw)
        let visualDirection = SIMD3(heading.x * cos(elevation), sin(elevation), heading.y * cos(elevation))
        events.append(.shot(ShotVisual(actor: index, weapon: weapon, origin: from,
                                      direction: visualDirection, traces: traces)))
        if index == 0 { adjustPitch(by: stats.kick * focus) }
    }

    private func rayImpact(from: SIMD3<Float>, direction: SIMD3<Float>, distance: Float,
                           owner: Int, melee: Bool) -> (actor: Int?, distance: Float) {
        var limit = distance
        var target: Int?
        for actor in state.actors where actor.alive && actor.team != state.actors[owner].team {
            let center = SIMD3(actor.position.x, actor.eye * 0.99, actor.position.y)
            let offset = center - from
            let projection = offset.x * direction.x + offset.y * direction.y + offset.z * direction.z
            guard projection > 0, projection < limit else { continue }
            let diff = offset - direction * projection
            let radius: Float = melee ? 1.1 : actor.stance == .prone ? 0.42 : 0.63
            let squared = diff.x * diff.x + diff.y * diff.y * 0.57 + diff.z * diff.z
            if squared < radius * radius {
                limit = projection
                target = actor.id
            }
        }
        return (target, limit)
    }

    private func updateNovas(_ delta: Float) {
        var active: [Nova] = []
        for var nova in state.novas {
            nova.time += delta
            if nova.time < nova.duration {
                active.append(nova)
                continue
            }
            events.append(.explosion(nova.target))
            let center = SIMD3(nova.target.x, Float(1), nova.target.y)
            for actor in state.actors where actor.alive && actor.team != state.actors[nova.owner].team {
                let offset = SIMD3(actor.position.x, actor.eye, actor.position.y) - center
                let distance = sqrt(offset.x * offset.x + offset.y * offset.y + offset.z * offset.z)
                guard distance < 6.8,
                      distance < 0.2 || arena.obstruction(from: center, direction: offset / distance, limit: distance) >= distance - 0.1 else { continue }
                hurt(actor.id, amount: Weapon.grenade.stats.damage * (1 - distance / 8), owner: nova.owner)
            }
        }
        state.novas = active
    }

    private func hurt(_ index: Int, amount: Float, owner: Int?, ignoresArmor: Bool = false) {
        guard state.actors[index].alive else { return }
        let shield = ignoresArmor ? 0 : min(state.actors[index].armor, amount * 0.65)
        state.actors[index].armor -= shield
        state.actors[index].health = max(0, state.actors[index].health - (amount - shield))
        if index == 0, amount >= 1 { events.append(.damage) }
        guard !state.actors[index].alive else { return }

        state.actors[index].respawn = 3
        state.actors[index].moving = false
        if let owner {
            state.actors[owner].kills += 1
            if state.config.mode == .deathmatch {
                if state.actors[owner].team == 0 {
                    state.blueScore += 1
                } else {
                    state.redScore += 1
                }
            }
        }
        let actor = state.actors[index]
        if state.config.mode.battleRoyale && actor.equipped != .melee {
            state.drops.append(Drop(id: state.nextID, position: actor.position, item: .weapon(actor.equipped)))
            state.nextID += 1
        }
    }

    private func resolveMatch() {
        let mode = state.config.mode
        if mode.battleRoyale {
            let teams = Set(state.actors.filter(\.alive).map(\.team))
            if !teams.contains(0) {
                state.outcome = .defeat
            } else if teams.count == 1 {
                state.outcome = .victory
            }
        } else if mode == .deathmatch {
            if max(state.blueScore, state.redScore) >= Self.targetScore || state.elapsed >= Self.deathmatchTime {
                state.outcome = state.blueScore > state.redScore ? .victory : .defeat
            }
        } else if player.kills >= 12 {
            state.outcome = .victory
        }
    }
}
