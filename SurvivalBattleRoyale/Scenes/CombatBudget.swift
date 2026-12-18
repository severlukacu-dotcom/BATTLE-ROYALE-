import Foundation

/// Presentation only. The simulation always runs every actor and shot.
struct CombatBudget {
    private var burst: Float = 0
    private var missed = 0
    private var busyUntil: Float = -1
    private var slowUntil: Float = -1
    private(set) var busy = false
    private(set) var slow = false

    mutating func update(actors: [Actor], viewer: Actor, events: [GameEvent],
                         time: Float, delta: Float, targetFPS: Int) {
        burst = max(0, burst - delta * 12)
        for event in events {
            if case let .shot(shot) = event, shot.actor != viewer.id, shot.weapon.firearm {
                burst = min(12, burst + 1)
            }
        }
        var nearby = 0
        for actor in actors where actor.id != viewer.id && actor.alive && !actor.parachute {
            let d = actor.position - viewer.position
            if d.x * d.x + d.y * d.y < 32 * 32 { nearby += 1 }
        }
        if nearby >= 5 || burst >= 4 { busyUntil = time + 2.5 }
        if delta > 0 {
            missed = max(0, missed + (delta * Float(targetFPS) > 1.35 ? 2 : -1))
            if missed >= 5 {
                slowUntil = time + 5
                missed = 0
            }
        }
        slow = time < slowUntil
        busy = slow || time < busyUntil
    }
}

/// Conservative camera bounds with extra space for limbs, shadows and parachutes.
struct CombatView {
    let frame: MatchCameraFrame
    let busy: Bool
    private let vertical: Float
    private let horizontal: Float
    private let detailScale: Float

    init(frame: MatchCameraFrame, aspect: Float, busy: Bool) {
        self.frame = frame
        self.busy = busy
        vertical = tan(frame.fieldOfView * .pi / 360)
        horizontal = vertical * max(aspect, 1)
        let zoom = min(1, vertical / 0.625)
        detailScale = zoom * (busy ? 1.52 : 1)
    }

    func visible(_ point: SIMD3<Float>, padding: Float) -> Bool {
        let d = point - frame.position
        func project(_ axis: SIMD3<Float>) -> Float { axis.x * d.x + axis.y * d.y + axis.z * d.z }
        let depth = project(frame.sight.direction)
        guard depth > -padding, depth < 185 + padding else { return false }
        let extent = max(0, depth) + padding
        return abs(project(frame.right)) <= extent * horizontal + padding &&
               abs(project(frame.up)) <= extent * vertical + padding
    }

    func actorDistance(_ actor: Actor, viewer: Actor) -> Float? {
        if actor.id == viewer.id { return 0 }
        let d = actor.position - viewer.position
        let height = actor.altitude - viewer.altitude
        let distance = sqrt(d.x * d.x + d.y * d.y + height * height)
        if distance > 5 {
            let center = SIMD3(actor.position.x, actor.altitude + 1, actor.position.y)
            if !visible(center, padding: actor.parachute ? 5 : 3) { return nil }
        }
        return distance * detailScale
    }

    // Only throttle the skeleton. Position, heading and visibility update on every frame.
    func poseRate(distance: Float) -> Float {
        if distance < 17 { return 0 }
        if distance < 33 { return busy ? 20 : 30 }
        return distance < 65 ? 15 : 10
    }
}

struct PoseClock {
    private var lastTime: Float?

    mutating func sample(at time: Float, rate: Float, id: Int, force: Bool) -> Float? {
        let previous = lastTime ?? time
        if rate > 0, !force, lastTime != nil {
            // Stagger work across bots even when the entire squad lands together.
            let phase = Float((id * 7) % 17) / 17
            if floor(previous * rate + phase) == floor(time * rate + phase) { return nil }
        }
        lastTime = time
        return bounded(time - previous, 0, 0.13)
    }
}
