import Foundation

struct TouchInput {
    var movement: Point = .zero

    private var pendingLook: Point = .zero
    private var fireHeld = false
    private var fireQueued = false

    mutating func drag(_ points: Point, sensitivity: Float, aiming: Bool, scoped: Bool = false, onFireButton: Bool) {
        let scale = 0.0046 * sensitivity * (scoped ? 0.43 : aiming ? 0.67 : 1)
        let verticalGain: Float = onFireButton ? (scoped ? 1.64 : 1.28) : 1
        pendingLook += Point(points.x, -points.y * verticalGain) * scale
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
