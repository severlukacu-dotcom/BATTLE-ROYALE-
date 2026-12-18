import Foundation

struct ShotAcoustics {
    let gain: Float
    let pan: Float
    let distant: Bool

    static func mix(origin: SIMD3<Float>, listener: Actor, local: Bool, occluded: Bool) -> ShotAcoustics? {
        if local { return ShotAcoustics(gain: 0.72, pan: 0, distant: false) }
        let offset = origin - SIMD3(listener.position.x, listener.eye, listener.position.y)
        let horizontal = Point(offset.x, offset.z)
        let radial = magnitude(horizontal)
        let distance = sqrt(radial * radial + offset.y * offset.y)
        guard distance < 119 else { return nil }
        let forward = facing(listener.viewYaw)
        let right = Point(-forward.y, forward.x)
        let side = horizontal.x * right.x + horizontal.y * right.y
        let pan = side / max(1, radial) * 0.83
        let taper = bounded((119 - distance) / 30, 0, 1)
        let gain = 0.48 / (1 + pow(distance / 31, 1.65)) * (occluded ? 0.51 : 1) * taper
        return ShotAcoustics(gain: gain, pan: pan, distant: occluded || distance > 34)
    }
}
