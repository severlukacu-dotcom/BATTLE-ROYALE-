import Foundation

struct HumanoidLegPose {
    let thigh: Float
    let knee: Float
    let ankle: Float

    // Measure the rig's sole relative to its hips while the boot is planted.
    var soleHeight: Float {
        let lower = thigh + knee
        return -0.009 - 0.425 * cos(thigh) + 0.029 * sin(thigh)
            - 0.389 * cos(lower) - 0.029 * sin(lower) - 0.122
    }
}

struct HumanoidPose {
    let left: HumanoidLegPose
    let right: HumanoidLegPose
    let hipsHeight: Float
    let bodyTilt: Float
    let chestTilt: Float
    let stride: Float
    let prone: Float
    let crouch: Float
    let bracing: Float
}

struct HumanoidMotion {
    private var posture: Float?
    private var phase: Float = 0
    private var walking: Float = 0
    private var jumping = false
    private var descendingOnCanopy = false
    private var previousSpeed: Float = 0
    private var landingTime: Float = 1
    private var landingStrength: Float = 0
    private var lead: Float = 1

    mutating func sample(_ actor: Actor, delta: Float) -> HumanoidPose {
        let dt = bounded(delta, 0, 0.067)
        let airborne = !actor.parachute && abs(actor.verticalSpeed) > 0.001
        if airborne && !jumping {
            lead = sin(phase) >= 0 ? 1 : -1
            landingTime = 1
        } else if (jumping || descendingOnCanopy) && !airborne && !actor.parachute {
            landingTime = 0
            landingStrength = bounded(abs(previousSpeed) / 5.3, 0.24, 1)
        }
        jumping = airborne
        descendingOnCanopy = actor.parachute
        previousSpeed = actor.verticalSpeed
        landingTime += dt

        let target: Float = actor.stance == .prone ? 2 : actor.stance == .crouching ? 1 : 0
        let previous = posture ?? target
        // Prone passes through the kneeling pose on the way down and back up.
        let next = previous + bounded(target - previous, -5.2 * dt, 5.2 * dt)
        posture = next
        let prone = ease(max(0, next - 1))
        let crouch = ease(min(next, 1)) * (1 - prone)
        let bracing = sin(prone * .pi)

        let gait: Float = actor.moving && !actor.parachute && !airborne ? 1 : 0
        walking += (gait - walking) * (1 - exp(-14 * dt))
        phase = (phase + dt * walking * (14 - 4 * crouch - 7 * prone)).truncatingRemainder(dividingBy: 2 * .pi)
        let stride = sin(phase) * walking

        let landingProgress = bounded(landingTime / 0.27, 0, 1)
        let compression = max(0, sin(landingProgress * .pi)) * (1 - 0.45 * landingProgress) * landingStrength
        let flight = bounded((1 - actor.verticalSpeed / 5.3) * 0.5, 0, 1)
        let tuck = max(0, sin(.pi * flight))
        let left = leg(swing: stride, lead: lead, actor: actor, crouch: crouch, prone: prone,
                       airborne: airborne, tuck: tuck, compression: compression)
        let right = leg(swing: -stride, lead: -lead, actor: actor, crouch: crouch, prone: prone,
                        airborne: airborne, tuck: tuck, compression: compression)

        let supportHeight = -min(left.soleHeight, right.soleHeight) + 0.009
        let uprightHeight = airborne || actor.parachute ? 0.945 : supportHeight
        let hipsHeight = uprightHeight + (0.225 - uprightHeight) * prone
        let tilt: Float = actor.parachute ? 0.10 : -1.47 * prone
        let chest = -0.10 * walking * (1 - prone) - 0.23 * crouch
            - 0.23 * compression + 0.12 * prone - (airborne ? 0.12 * tuck : 0)
        return HumanoidPose(left: left, right: right, hipsHeight: hipsHeight, bodyTilt: tilt,
                            chestTilt: chest, stride: stride, prone: prone, crouch: crouch, bracing: bracing)
    }

    private func leg(swing: Float, lead: Float, actor: Actor, crouch: Float, prone: Float,
                     airborne: Bool, tuck: Float, compression: Float) -> HumanoidLegPose {
        if actor.parachute {
            return HumanoidLegPose(thigh: 0.40 + 0.16 * lead, knee: -0.87 + 0.11 * lead, ankle: 0.12)
        }
        if airborne {
            // Trail the rear boot after launch, tuck near the apex, then extend before contact.
            let thigh = 0.05 * lead + tuck * (0.55 + 0.23 * lead)
            let knee = -0.10 - tuck * (1.07 - 0.18 * lead)
            return HumanoidLegPose(thigh: thigh, knee: knee, ankle: -0.18 * tuck)
        }
        let thigh = 0.08 + (0.63 - 0.27 * crouch) * swing + 0.89 * crouch + 0.46 * compression
        let knee = -0.15 - max(0, -swing) * 0.83 - 1.63 * crouch - 1.06 * compression
        let crawlThigh = 0.10 + 0.31 * swing
        let crawlKnee = -0.29 - max(0, swing) * 0.61
        return HumanoidLegPose(
            thigh: thigh + (crawlThigh - thigh) * prone,
            knee: knee + (crawlKnee - knee) * prone,
            ankle: (-thigh - knee - swing * 0.18) * (1 - prone) + prone * (0.38 + swing * 0.13)
        )
    }

    private func ease(_ fraction: Float) -> Float {
        fraction * fraction * (3 - 2 * fraction)
    }
}
