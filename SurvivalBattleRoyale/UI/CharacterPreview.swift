import SceneKit
import SwiftUI

struct CharacterPreview: View {
    let outfit: Outfit
    @State private var rotation: Float = -0.26
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            PortraitScene(outfit: outfit, angle: rotation + Float(drag) * 0.012)
                .id(outfit)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3)
                    .updating($drag) { value, state, _ in state = value.translation.width }
                    .onEnded { value in
                        rotation = (rotation + Float(value.translation.width) * 0.012)
                            .truncatingRemainder(dividingBy: 2 * .pi)
                    })
                .accessibilityLabel("Mô hình nhân vật \(outfit.rawValue)")
                .accessibilityAction(named: Text("Xoay nhân vật")) { rotation += .pi / 4 }
            Label("Vuốt để xoay", systemImage: "arrow.clockwise")
                .font(VIPTheme.mono(9))
                .foregroundColor(VIPTheme.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(VIPTheme.ink.opacity(0.85))
                .padding(.bottom, 7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .background(VIPTheme.panel)
        .overlay(Rectangle().strokeBorder(VIPTheme.muted.opacity(0.28)).allowsHitTesting(false))
    }
}

private struct PortraitScene: UIViewRepresentable {
    let outfit: Outfit
    let angle: Float

    func makeCoordinator() -> CharacterModel { CharacterModel(outfit: outfit, friendly: true) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(hex: 0x182630)
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 37
        camera.position = SCNVector3(0, 1.42, -3.08)
        scene.rootNode.addChildNode(camera)
        camera.look(at: SCNVector3(0, 0.94, 0))
        view.pointOfView = camera

        scene.rootNode.addChildNode(light(.directional, 960, 0xffead4, SCNVector3(-0.36, 2.66, 0.08)))
        scene.rootNode.addChildNode(light(.directional, 540, 0x92c6dd, SCNVector3(-0.28, -0.67, 0.1)))
        scene.rootNode.addChildNode(light(.ambient, 420, 0xd2e4ec, SCNVector3Zero))

        let platform = Geometry.cylinder(0.45, 0.035, UIColor(hex: 0x253642))
        platform.position.y = -0.019
        scene.rootNode.addChildNode(platform)
        let rim = Geometry.paint(SCNTorus(ringRadius: 0.45, pipeRadius: 0.005), Geometry.mint, glow: true)
        rim.position.y = -0.016
        scene.rootNode.addChildNode(rim)
        scene.rootNode.addChildNode(context.coordinator.root)
        context.coordinator.display(angle)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.display(angle)
        view.setNeedsDisplay()
    }

    private func light(_ type: SCNLight.LightType, _ intensity: CGFloat, _ color: UInt32,
                       _ rotation: SCNVector3) -> SCNNode {
        let source = SCNLight()
        source.type = type
        source.intensity = intensity
        source.color = UIColor(hex: color)
        let node = SCNNode()
        node.light = source
        node.eulerAngles = rotation
        return node
    }
}
