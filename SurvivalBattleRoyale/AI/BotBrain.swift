import Foundation

extension Simulation {
    func updateBot(_ index: Int, _ delta: Float) {
        var actor = state.actors[index]
        let mode = state.config.mode
        let difficulty = state.config.difficulty
        if actor.parachute {
            let drift = facing(actor.yaw) * delta * 1.9
            actor.position = arena.move(from: actor.position, by: drift, height: actor.altitude)
            state.actors[index] = actor
            return
        }

        actor.botThink -= delta
        let outside = mode.battleRoyale && magnitude(actor.position - state.zone.center) > state.zone.radius - 4
        if actor.botThink <= 0 {
            actor.botThink = state.random.value(0.24, 0.42)
            if actor.health < 67 && actor.medkits > 0 {
                actor.medkits -= 1
                actor.health = min(100, actor.health + 44)
            }
            let enemy = nearestEnemy(to: actor, within: difficulty.detection)
            actor.botEnemy = enemy?.id
            let usable = actor.slots[actor.selected]
            let needsGun = usable.weapon == .melee || usable.ammo + usable.reserve == 0
            if outside {
                actor.botTarget = arena.openPoint(state.zone.center + facing(Float(index) * 2.4) * min(8, state.zone.radius * 0.42))
                actor.stance = .standing
            } else if mode == .training {
                actor.botEnemy = nil
                actor.botTarget = arena.openPoint(actor.spawn + facing(state.elapsed * 0.55 + Float(index)) * 4)
            } else if needsGun, let loot = closestDrop(to: actor.position, within: 46, filter: { item in
                if case let .weapon(weapon) = item { return weapon != .grenade && weapon != .melee }
                return false
            }) {
                actor.botTarget = loot.position
            } else if let enemy {
                actor.botTarget = combatDestination(actor, enemy)
            } else if actor.team == 0 && player.alive && magnitude(actor.position - player.position) > 13 {
                actor.botTarget = arena.openPoint(player.position + facing(Float(index) * 2.4) * 8)
                actor.stance = .standing
            } else if let loot = closestDrop(to: actor.position, within: 16, filter: { item in
                switch item {
                case .armor: return actor.armor < 35
                case .medkit: return actor.medkits == 0
                case .ammo: return usable.weapon != .melee && usable.reserve < usable.weapon.stats.capacity
                case .weapon: return false
                }
            }) {
                actor.botTarget = loot.position
            } else if actor.botTarget == nil || magnitude((actor.botTarget ?? actor.position) - actor.position) < 2.5 {
                let radius: Float = mode.battleRoyale ? max(1, state.zone.radius - 9) : 31
                actor.botTarget = arena.openPoint((mode.battleRoyale ? state.zone.center : .zero) +
                    facing(state.random.value(-.pi, .pi)) * state.random.value(0, radius))
                actor.stance = .standing
            }
        }

        if let goal = actor.botTarget {
            let toGoal = goal - actor.position
            if magnitude(toGoal) > 0.82 {
                let movement = botMovement(from: actor.position, toward: toGoal, index: index)
                let previous = actor.position
                actor.position = arena.move(from: previous, by: movement * delta * (actor.stance == .standing ? 5.5 : 3.8), height: 0)
                actor.moving = magnitude(actor.position - previous) > 0.005
                if actor.botEnemy == nil || outside { actor.yaw = atan2(movement.x, -movement.y) }
            } else {
                actor.moving = false
            }
        }

        var pitch: Float?
        if !outside, let enemyID = actor.botEnemy {
            let enemy = state.actors[enemyID]
            let offset = enemy.position - actor.position
            let distance = magnitude(offset)
            if enemy.alive, distance < min(actor.equipped.stats.reach * 0.93, difficulty.detection),
               arena.visible(from: actor, to: enemy) {
                actor.yaw = atan2(offset.x, -offset.y)
                pitch = atan2(enemy.eye - actor.eye, max(0.2, distance))
            }
        }
        state.actors[index] = actor

        if mode != .training, let loot = closestDrop(to: actor.position, within: 1.65, filter: { item in
            switch item {
            case .weapon(.grenade), .weapon(.melee): return false
            case .weapon: return actor.equipped == .melee || actor.slots[actor.selected].ammo + actor.slots[actor.selected].reserve == 0
            case .ammo: return actor.equipped != .melee && actor.slots[actor.selected].reserve < actor.equipped.stats.capacity
            case .armor: return actor.armor < 30
            case .medkit: return actor.medkits == 0
            }
        }) {
            collect(loot, actor: index)
        }
        if let pitch { fire(index, pitch: pitch) }
    }

    private func nearestEnemy(to actor: Actor, within radius: Float) -> Actor? {
        var nearest: Actor?
        var best = radius
        for candidate in state.actors where candidate.alive && !candidate.parachute && candidate.team != actor.team {
            let distance = magnitude(candidate.position - actor.position)
            if distance < best && arena.visible(from: actor, to: candidate) {
                nearest = candidate
                best = distance
            }
        }
        return nearest
    }

    private func combatDestination(_ actor: Actor, _ enemy: Actor) -> Point {
        if actor.health < 53,
           let cover = arena.cover.filter({ magnitude($0.position - actor.position) < 13 && $0.height > 1.15 })
               .min(by: { magnitude($0.position - actor.position) < magnitude($1.position - actor.position) }) {
            let away = normalized(cover.position - enemy.position)
            return arena.openPoint(cover.position + away * (magnitude(cover.halfSize) + 0.95))
        }
        let offset = enemy.position - actor.position
        let distance = magnitude(offset)
        if actor.equipped == .melee || distance > min(18, actor.equipped.stats.reach * 0.65) {
            return arena.openPoint(enemy.position)
        }
        let direction = normalized(offset)
        let strafe = Point(-direction.y, direction.x) * (actor.id.isMultiple(of: 2) ? 4 : -4)
        return arena.openPoint(actor.position + strafe - direction * (distance < 5 ? 3 : 0))
    }

    private func botMovement(from position: Point, toward offset: Point, index: Int) -> Point {
        let direction = normalized(offset)
        if arena.isOpen(position + direction * 1.5) { return direction }
        let yaw = atan2(direction.x, -direction.y)
        let sign: Float = index.isMultiple(of: 2) ? 1 : -1
        for angle: Float in [0.64, 1.18, 1.75, 2.3] {
            let around = facing(yaw + angle * sign)
            if arena.isOpen(position + around * 1.1) { return around }
            let other = facing(yaw - angle * sign)
            if arena.isOpen(position + other * 1.1) { return other }
        }
        return .zero
    }
}
