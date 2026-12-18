import Foundation

struct MatchCameraFrame {
    let position: SIMD3<Float>
    let focus: SIMD3<Float>
    let fieldOfView: Float
    let firstPerson: Bool
    let hideFollowedBody: Bool
}

struct MatchCamera {
    private var subjectID: Int?
    private var wasFirstPerson = false
    private var boom: Float = 0
    private var fieldOfView: Float = 64
    // Smooth the rig in character space so the camera never sweeps through a wall.
    private var arm = SIMD3<Float>(0.74, 0.49, 3.45)

    mutating func update(arena: Arena, subject: Actor, pitch: Float, aiming: Bool,
                         preferFirstPerson: Bool, delta: Float) -> MatchCameraFrame {
        let firstPerson = preferFirstPerson && subject.alive && !subject.parachute
        let reset = subjectID != subject.id || wasFirstPerson != firstPerson
        subjectID = subject.id
        wasFirstPerson = firstPerson
        let eye = SIMD3(subject.position.x, subject.eye, subject.position.y)
        let forward = facing(subject.yaw)
        let right = Point(-forward.y, forward.x)
        let looking = subject.parachute ? max(-1.10, pitch - 0.24) : pitch
        let ray = SIMD3(forward.x * cos(looking), sin(looking), forward.y * cos(looking))

        let wantedFOV: Float = subject.parachute ? 72 : aiming ? (subject.equipped == .sniper ? 31 : 46) : 64
        let frame = bounded(delta, 0, 0.067)
        fieldOfView += (wantedFOV - fieldOfView) * (reset ? 1 : 1 - exp(-14 * frame))
        if firstPerson {
            // The FPS camera follows the exact origin and direction used by the shot.
            return MatchCameraFrame(position: eye, focus: eye + ray * 32, fieldOfView: fieldOfView,
                                    firstPerson: true, hideFollowedBody: true)
        }

        let normalArm: SIMD3<Float>
        if subject.parachute {
            normalArm = SIMD3(0.52, 3.25, 6.8)
        } else if aiming {
            normalArm = SIMD3(0.48, 0.25, 1.95)
        } else {
            normalArm = SIMD3(0.74, subject.stance == .prone ? 0.48 : 0.56, 3.45)
        }
        arm += (normalArm - arm) * (reset ? 1 : 1 - exp(-13 * frame))

        // Keep a clearance margin around the near plane, including at corners.
        let level = right * arm.x - forward * arm.z
        let offset = SIMD3(level.x, arm.y - bounded(looking, -0.65, 0.52) * 0.38, level.y)
        let length = cameraLength(offset)
        let direction = offset / length
        var clear = length
        for cover in arena.cover {
            if let hit = cover.intersection(start: eye, direction: direction, limit: clear, padding: 0.20) {
                clear = hit
            }
        }
        if direction.y < 0 {
            clear = min(clear, max(0, (0.18 - eye.y) / direction.y))
        }
        let allowed = clear < length ? max(0, clear - 0.06) : length
        if reset || allowed < boom {
            boom = allowed
        } else {
            boom += (allowed - boom) * (1 - exp(-8 * frame))
        }
        let position = eye + direction * boom

        // Look at the first map surface on the aim ray. This corrects the old
        // fixed-distance parallax on nearby walls without changing shot physics.
        let far: Float = aiming ? max(24, subject.equipped.stats.reach) : 42
        let hit = subject.parachute ? 38 : arena.obstruction(from: eye, direction: ray, limit: far)
        let focus = eye + ray * max(hit, 0.65)
        return MatchCameraFrame(position: position, focus: focus, fieldOfView: fieldOfView,
                                firstPerson: false, hideFollowedBody: boom < 0.84 && !subject.parachute)
    }

    private func cameraLength(_ vector: SIMD3<Float>) -> Float {
        sqrt(vector.x * vector.x + vector.y * vector.y + vector.z * vector.z)
    }
}
