import Foundation

struct CameraSight {
    let position: SIMD3<Float>
    let direction: SIMD3<Float>
}

struct ShotCameraRequest {
    let rig: MatchCamera
    let firstPerson: Bool
}

struct MatchCameraFrame {
    let position: SIMD3<Float>
    let focus: SIMD3<Float>
    let fieldOfView: Float
    let firstPerson: Bool
    let scoped: Bool
    let hideFollowedBody: Bool
    let sight: CameraSight
}

struct MatchCamera {
    private var subjectID: Int?
    private var wasFirstPerson = false
    private var boom: Float = 0
    private var fieldOfView: Float = 64
    private var eyeHeight: Float = 1.44
    private var bodyHidden = false
    private var arm = SIMD3<Float>(0.74, 0.49, 3.45)

    mutating func update(arena: Arena, subject: Actor, pitch: Float, aiming: Bool,
                         preferFirstPerson: Bool, delta: Float) -> MatchCameraFrame {
        let scope = aiming && subject.equipped == .sniper && subject.reload <= 0 && subject.alive && !subject.parachute
        let firstPerson = (preferFirstPerson || scope) && subject.alive && !subject.parachute
        let changedSubject = subjectID != subject.id
        let reset = changedSubject || wasFirstPerson != firstPerson
        subjectID = subject.id
        wasFirstPerson = firstPerson

        let eye = SIMD3(subject.position.x, subject.eye, subject.position.y)
        let forward = facing(subject.yaw)
        let right = Point(-forward.y, forward.x)
        let looking = subject.parachute ? max(-1.10, pitch - 0.24) : pitch
        let cosine = cos(looking)
        let sine = sin(looking)
        let ray = SIMD3(forward.x * cosine, sine, forward.y * cosine)

        let wantedFOV: Float = subject.parachute ? 72 : scope ? 20.5 : aiming ? 46 : 64
        let frame = bounded(delta, 0, 0.067)
        fieldOfView += (wantedFOV - fieldOfView) * (changedSubject ? 1 : 1 - exp(-16 * frame))
        let response: Float = reset ? 1 : 1 - exp(-13 * frame)
        let wantedHeight = subject.eye - subject.altitude
        eyeHeight += (wantedHeight - eyeHeight) * response
        let anchor = scope ? eye : SIMD3(eye.x, subject.altitude + eyeHeight, eye.z)

        if firstPerson {
            return MatchCameraFrame(position: anchor, focus: anchor + ray * 32, fieldOfView: fieldOfView,
                                    firstPerson: true, scoped: scope, hideFollowedBody: true,
                                    sight: CameraSight(position: anchor, direction: ray))
        }

        let normalArm: SIMD3<Float>
        if subject.parachute {
            normalArm = SIMD3(0.52, 3.25, 6.8)
        } else if aiming {
            normalArm = SIMD3(0.48, 0.25, 1.95)
        } else {
            normalArm = SIMD3(0.74, subject.stance == .prone ? 0.48 : 0.56, 3.45)
        }
        arm += (normalArm - arm) * response

        // Clearance only changes boom length, never the camera's look direction.
        let level = right * arm.x - forward * arm.z
        let offset = SIMD3(level.x, arm.y - bounded(looking, -0.65, 0.52) * 0.38, level.y)
        let length = sqrt(Self.dot(offset, offset))
        let direction = offset / length
        var clear = length
        for cover in arena.cover {
            if let hit = cover.intersection(start: anchor, direction: direction, limit: clear, padding: 0.20) {
                clear = hit
            }
        }
        if direction.y < 0 {
            clear = min(clear, max(0, (0.18 - anchor.y) / direction.y))
        }
        let allowed = clear < length ? max(0, clear - 0.06) : length
        if reset || allowed < boom {
            boom = allowed
        } else {
            boom += (allowed - boom) * (1 - exp(-8 * frame))
        }
        let position = anchor + direction * boom
        bodyHidden = !subject.parachute && boom < (!reset && bodyHidden ? 0.98 : 0.81)

        return MatchCameraFrame(position: position, focus: position + ray * 32, fieldOfView: fieldOfView,
                                firstPerson: false, scoped: false, hideFollowedBody: bodyHidden,
                                sight: CameraSight(position: position, direction: ray))
    }

    private static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }
}
