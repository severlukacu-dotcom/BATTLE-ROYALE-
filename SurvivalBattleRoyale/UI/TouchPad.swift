import SwiftUI
import UIKit

struct TouchPad: UIViewRepresentable {
    enum Kind {
        case joystick, look, fire
    }

    let kind: Kind
    let session: MatchSession

    func makeUIView(context: Context) -> Surface {
        Surface(kind: kind, session: session)
    }

    func updateUIView(_ view: Surface, context: Context) {
        if session.paused { view.clear() }
    }

    final class Surface: UIView {
        private let kind: Kind
        private weak var session: MatchSession?
        private weak var tracked: UITouch?
        private var previous = CGPoint.zero
        private let knob = CALayer()
        private let rim = CALayer()

        init(kind: Kind, session: MatchSession) {
            self.kind = kind
            self.session = session
            super.init(frame: .zero)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
            isAccessibilityElement = kind != .look
            accessibilityLabel = kind == .fire ? "Bắn" : kind == .joystick ? "Cần di chuyển" : nil
            if kind == .fire {
                accessibilityTraits = [.button]
                accessibilityHint = "Giữ để bắn, kéo để chỉnh tâm"
            }
            if kind == .joystick {
                rim.backgroundColor = UIColor(hex: 0x101d26).withAlphaComponent(0.63).cgColor
                rim.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
                rim.borderWidth = 1
                layer.addSublayer(rim)
                knob.backgroundColor = UIColor(hex: 0x547476).withAlphaComponent(0.86).cgColor
                knob.borderColor = UIColor(hex: 0x79dfce).withAlphaComponent(0.76).cgColor
                knob.borderWidth = 1
                layer.addSublayer(knob)
            }
        }

        required init?(coder: NSCoder) { fatalError("TouchPad is created in code") }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard kind == .joystick else { return }
            let diameter = min(bounds.width, bounds.height)
            rim.bounds = CGRect(x: 0, y: 0, width: diameter - 4, height: diameter - 4)
            rim.position = centerPoint
            rim.cornerRadius = rim.bounds.width / 2
            knob.bounds = CGRect(x: 0, y: 0, width: diameter * 0.40, height: diameter * 0.40)
            knob.cornerRadius = knob.bounds.width / 2
            if tracked == nil { knob.position = centerPoint }
        }

        private var centerPoint: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard tracked == nil, let touch = touches.first else { return }
            tracked = touch
            previous = touch.location(in: kind == .joystick ? self : nil)
            switch kind {
            case .joystick: move(to: previous)
            case .look: session?.beginLook()
            case .fire: session?.firing(true)
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let tracked, touches.contains(tracked) else { return }
            move(tracked)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let tracked, touches.contains(tracked) else { return }
            if kind != .joystick { move(tracked) }
            clear()
        }

        private func move(_ touch: UITouch) {
            // Use window coordinates for swipes, even if the HUD moves underneath the finger.
            let current = touch.location(in: kind == .joystick ? self : nil)
            if kind == .joystick {
                move(to: current)
            } else {
                session?.look(delta: CGPoint(x: current.x - previous.x, y: current.y - previous.y),
                              onFireButton: kind == .fire)
            }
            previous = current
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let tracked, touches.contains(tracked) { clear() }
        }

        override func accessibilityActivate() -> Bool {
            guard kind == .fire else { return false }
            session?.firing(true)
            session?.firing(false)
            return true
        }

        func clear() {
            tracked = nil
            switch kind {
            case .joystick:
                placeKnob(centerPoint)
                session?.setMovement(.zero)
            case .fire: session?.firing(false)
            case .look: break
            }
        }

        private func move(to point: CGPoint) {
            let drag = Point(Float(point.x - centerPoint.x), Float(point.y - centerPoint.y))
            let limit = max(1, Float(bounds.width) * 0.29)
            let vector = magnitude(drag) > limit ? normalized(drag) * limit : drag
            placeKnob(CGPoint(x: centerPoint.x + CGFloat(vector.x), y: centerPoint.y + CGFloat(vector.y)))
            session?.setMovement(vector / limit)
        }

        private func placeKnob(_ point: CGPoint) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            knob.position = point
            CATransaction.commit()
        }
    }
}
