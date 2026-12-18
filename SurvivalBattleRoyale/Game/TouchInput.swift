import Foundation

struct TouchInput {
    var movement: Point = .zero

    private var pendingLook: Point = .zero
    private var panDrift: Float?
    private var fireHeld = false
    private var fireQueued = false

    mutating func beginLook() { panDrift = nil }

    mutating func drag(_ points: Point, sensitivity: Float, aiming: Bool, optic: WeaponOptic? = nil, onFireButton: Bool) {
        let zoomGain = optic.map { max(0.43, $0.fieldOfView / 69) } ?? (aiming ? 0.67 : 1)
        let scale = 0.0046 * sensitivity * zoomGain
        let verticalGain: Float = onFireButton ? (optic == .scope ? 1.64 : 1.28) : 1
        var vertical = points.y
        // Suppress thumb wobble during horizontal pans. A deliberate diagonal
        // or vertical drag releases the lock. Never filter the firing finger.
        if !onFireButton {
            if abs(points.x) > 0 && abs(points.y) <= abs(points.x) * 0.16 {
                panDrift = 0
                vertical = 0
            } else if let drift = panDrift {
                let travel = drift + points.y
                if abs(travel) <= 1.5 {
                    panDrift = travel
                    vertical = 0
                } else {
                    panDrift = nil
                    vertical = travel
                }
            }
        }
        pendingLook += Point(points.x, -vertical * verticalGain) * scale
    }

    mutating func fire(_ held: Bool) {
        if held && !fireHeld { fireQueued = true }
        fireHeld = held
    }

    mutating func takeLook() -> Point {
        let result = pendingLook
        pendingLook = .zero
        return result
    }

    mutating func takeControls() -> Controls {
        let firing = fireQueued || fireHeld
        fireQueued = false
        return Controls(move: movement, fire: firing)
    }
}
