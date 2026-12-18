import Foundation
#if canImport(simd)
import simd
#endif

struct CameraSight {
    let position: SIMD3<Float>
    let direction: SIMD3<Float>
}

struct ShotCameraRequest {
    let rig: MatchCamera
    let firstPerson: Bool
}

struct MatchCameraFrame {
    let sight: CameraSight
    let right: SIMD3<Float>
    let up: SIMD3<Float>
    let fieldOfView: Float
    let firstPerson: Bool
    let optic: WeaponOptic?
    let hideFollowedBody: Bool
    var position: SIMD3<Float> { sight.position }

    #if canImport(simd)
    // SceneKit looks down local -Z. Rebuild all three axes instead of rotating
    // the previous frame toward the new target, which can carry roll across turns.
    var transform: simd_float4x4 {
        simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0),
                                SIMD4(-sight.direction, 0), SIMD4(position, 1)))
    }
    #endif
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
        let canAim = subject.alive && !subject.parachute
        let optic = aiming && canAim && subject.reload <= 0 ? subject.equipped.optic : nil
        let firstPerson = (preferFirstPerson || optic != nil) && canAim
        let changedSubject = subjectID != subject.id
        let reset = changedSubject || wasFirstPerson != firstPerson
        subjectID = subject.id
        wasFirstPerson = firstPerson

        let eye = SIMD3(subject.position.x, subject.eye, subject.position.y)
        let offsetAngles = optic == nil ? Point.zero : subject.viewOffset
        let forward = facing(subject.yaw + offsetAngles.x)
        let right = Point(-forward.y, forward.x)
        let looking = subject.parachute ? max(-1.10, pitch - 0.24) : bounded(pitch + offsetAngles.y, -0.85, 0.62)
        let cosine = cos(looking)
        let sine = sin(looking)
        let ray = SIMD3(forward.x * cosine, sine, forward.y * cosine)
        let horizontal = SIMD3(right.x, 0, right.y)
        let up = SIMD3(-forward.x * sine, cosine, -forward.y * sine)

        let wantedFOV: Float = subject.parachute ? 72 : optic?.fieldOfView ?? (aiming && !subject.equipped.firearm ? 46 : 64)
        let frame = bounded(delta, 0, 0.067)
        fieldOfView += (wantedFOV - fieldOfView) * (changedSubject ? 1 : 1 - exp(-16 * frame))
        let response: Float = reset ? 1 : 1 - exp(-13 * frame)
        let wantedHeight = subject.eye - subject.altitude
        eyeHeight += (wantedHeight - eyeHeight) * response
        let anchor = optic != nil ? eye : SIMD3(eye.x, subject.altitude + eyeHeight, eye.z)

        if firstPerson {
            return MatchCameraFrame(sight: CameraSight(position: anchor, direction: ray), right: horizontal, up: up,
                                    fieldOfView: fieldOfView, firstPerson: true, optic: optic, hideFollowedBody: true)
        }

        let normalArm: SIMD3<Float>
        if subject.parachute {
            normalArm = SIMD3(0.52, 3.25, 6.8)
        } else if aiming && !subject.equipped.firearm {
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

        return MatchCameraFrame(sight: CameraSight(position: position, direction: ray), right: horizontal, up: up,
                                fieldOfView: fieldOfView, firstPerson: false, optic: nil, hideFollowedBody: bodyHidden)
    }

    private static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }
}
