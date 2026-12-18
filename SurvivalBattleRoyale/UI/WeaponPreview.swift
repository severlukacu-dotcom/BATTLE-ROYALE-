import SceneKit
import SwiftUI

struct WeaponPreview: View {
    let weapon: Weapon
    @State private var orbit: Float = -0.18
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            WeaponStudio(weapon: weapon, angle: orbit + Float(drag) * 0.012)
                .id(weapon)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3)
                    .updating($drag) { value, state, _ in state = value.translation.width }
                    .onEnded { value in
                        orbit = (orbit + Float(value.translation.width) * 0.012)
                            .truncatingRemainder(dividingBy: .pi * 2)
                    })
                .accessibilityLabel("Mô hình 3D \(weapon.stats.name)")
                .accessibilityAction(named: Text("Xoay mô hình")) { orbit += .pi / 4 }
            Text("Vuốt để xoay")
                .font(VIPTheme.mono(10))
                .foregroundColor(VIPTheme.muted)
                .padding(8)
                .allowsHitTesting(false)
        }
        .background(VIPTheme.panel)
        .overlay(Rectangle().strokeBorder(VIPTheme.muted.opacity(0.28)).allowsHitTesting(false))
    }
}

private struct WeaponStudio: UIViewRepresentable {
    let weapon: Weapon
    let angle: Float

    func makeCoordinator() -> SCNNode { SCNNode() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(hex: 0x162129)
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false
        let rig = context.coordinator
        scene.rootNode.addChildNode(rig)

        let model = WeaponModel(weapon)
        let bounds = model.root.boundingBox
        let center = SCNVector3((bounds.min.x + bounds.max.x) / 2, (bounds.min.y + bounds.max.y) / 2,
                                (bounds.min.z + bounds.max.z) / 2)
        let width = max(bounds.max.z - bounds.min.z, 0.18)
        let scale = 1.45 / width
        model.root.scale = SCNVector3(scale, scale, scale)
        model.root.position = SCNVector3(-center.x * scale, -center.y * scale, -center.z * scale)
        rig.addChildNode(model.root)

        let lens = SCNNode()
        lens.camera = SCNCamera()
        lens.camera?.fieldOfView = 32
        lens.position = SCNVector3(3.25, 0.93, -0.53)
        scene.rootNode.addChildNode(lens)
        lens.look(at: SCNVector3Zero)
        view.pointOfView = lens

        let sky = (0..<6).compactMap { UIImage(named: "FrostSky" + String($0)) }
        if sky.count == 6 {
            scene.lightingEnvironment.contents = sky
            scene.lightingEnvironment.intensity = 0.84
        }
        studioLight(in: scene, at: SCNVector3(2, 3.4, -1.7), color: 0xffe0bb, intensity: 1080)
        studioLight(in: scene, at: SCNVector3(-2, 1.9, 1), color: 0x89b8d4, intensity: 740)
        rig.eulerAngles.y = angle
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.eulerAngles.y = angle
        view.setNeedsDisplay()
    }

    private func studioLight(in scene: SCNScene, at position: SCNVector3, color: UInt32, intensity: CGFloat) {
        let node = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.color = UIColor(hex: color)
        light.intensity = intensity
        node.light = light
        node.position = position
        scene.rootNode.addChildNode(node)
        node.look(at: SCNVector3Zero)
    }
}
