import Foundation

struct AimDisplay: Equatable {
    // Offsets from screen center, expressed in viewport heights.
    var guide: Point = .zero
    var blocked: Point?
}

struct MatchCameraFrame {
    let position: SIMD3<Float>
    let focus: SIMD3<Float>
    let fieldOfView: Float
    let firstPerson: Bool
    let hideFollowedBody: Bool
    let aimDisplay: AimDisplay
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
        let firstPerson = preferFirstPerson && subject.alive && !subject.parachute
        let reset = subjectID != subject.id || wasFirstPerson != firstPerson
        subjectID = subject.id
        wasFirstPerson = firstPerson

        let eye = SIMD3(subject.position.x, subject.eye, subject.position.y)
        let forward = facing(subject.yaw)
        let right = Point(-forward.y, forward.x)
        let looking = subject.parachute ? max(-1.10, pitch - 0.24) : pitch
        let cosine = cos(looking)
        let sine = sin(looking)
        let ray = SIMD3(forward.x * cosine, sine, forward.y * cosine)
        let up = SIMD3(-forward.x * sine, cosine, -forward.y * sine)
        let rightAxis = SIMD3(right.x, 0, right.y)

        let wantedFOV: Float = subject.parachute ? 72 : aiming ? (subject.equipped == .sniper ? 31 : 46) : 64
        let frame = bounded(delta, 0, 0.067)
        fieldOfView += (wantedFOV - fieldOfView) * (reset ? 1 : 1 - exp(-14 * frame))
        let response: Float = reset ? 1 : 1 - exp(-13 * frame)
        let wantedHeight = subject.eye - subject.altitude
        eyeHeight += (wantedHeight - eyeHeight) * response
        let anchor = SIMD3(eye.x, subject.altitude + eyeHeight, eye.z)

        let makeDisplay = { (position: SIMD3<Float>, fieldOfView: Float) -> AimDisplay in
            guard !subject.parachute else { return AimDisplay() }
            let scale = 2 * tan(fieldOfView * .pi / 360)
            func project(_ distance: Float) -> Point {
                let point = eye + ray * distance - position
                let depth = max(0.25, Self.dot(point, ray)) * scale
                return Point(Self.dot(point, rightAxis), -Self.dot(point, up)) / depth
            }

            // Keep the main reticle at a consistent convergence distance during a pan.
            // A separate dot marks a nearby surface along the real shot ray.
            let guide = project(42)
            let shortRange = min(8, subject.equipped.stats.reach)
            let contact = arena.obstruction(from: eye, direction: ray, limit: shortRange)
            guard contact < shortRange - 0.01 else { return AimDisplay(guide: guide) }
            let blocked = project(contact)
            let visible = magnitude(blocked - guide) > 0.021 && magnitude(blocked) < 0.32
            return AimDisplay(guide: guide, blocked: visible ? blocked : nil)
        }
        if firstPerson {
            return MatchCameraFrame(position: anchor, focus: anchor + ray * 32, fieldOfView: fieldOfView,
                                    firstPerson: true, hideFollowedBody: true,
                                    aimDisplay: makeDisplay(anchor, fieldOfView))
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
                                firstPerson: false, hideFollowedBody: bodyHidden,
                                aimDisplay: makeDisplay(position, fieldOfView))
    }

    private static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }
}
