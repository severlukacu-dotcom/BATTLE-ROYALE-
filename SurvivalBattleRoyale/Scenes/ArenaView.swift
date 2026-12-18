import SceneKit
import SwiftUI

struct ArenaView: UIViewRepresentable {
    let session: MatchSession

    func makeCoordinator() -> Coordinator { Coordinator(session: session) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = session.world.scene
        view.pointOfView = session.world.camera
        view.preferredFramesPerSecond = session.preferences.highFrameRate ? 60 : 30
        view.antialiasingMode = .multisampling2X
        view.rendersContinuously = false
        view.isPlaying = !session.paused
        view.isUserInteractionEnabled = false
        let link = CADisplayLink(target: context.coordinator, selector: #selector(Coordinator.frame(_:)))
        link.preferredFramesPerSecond = view.preferredFramesPerSecond
        link.add(to: .main, forMode: .common)
        context.coordinator.link = link
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        view.isPlaying = !session.paused
        context.coordinator.link?.isPaused = session.paused
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        coordinator.link?.invalidate()
        coordinator.link = nil
        view.isPlaying = false
        view.scene = nil
    }

    final class Coordinator: NSObject {
        let session: MatchSession
        var link: CADisplayLink?

        init(session: MatchSession) {
            self.session = session
        }

        @objc func frame(_ link: CADisplayLink) {
            session.tick(link.timestamp)
        }
    }
}
