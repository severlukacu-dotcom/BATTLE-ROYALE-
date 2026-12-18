import Foundation
import SceneKit
import UIKit
import simd

enum HumanoidJoint: String, Codable, CaseIterable {
    case hips, spine, chest, neck, head
    case shoulderL, elbowL, wristL, thighL, kneeL, ankleL
    case shoulderR, elbowR, wristR, thighR, kneeR, ankleR
}

struct HumanoidBone: Decodable {
    let name: HumanoidJoint
    let parent: HumanoidJoint?
    let position: SIMD3<Float>
}

struct MountedHumanoid {
    let joints: [HumanoidJoint: SCNNode]
    let detailed: SCNNode
    let distant: SCNNode?

    func updateDetail(distance: Float) {
        guard let distant else { return }
        let highDetail = distance < (detailed.isHidden ? 27 : 32)
        guard detailed.isHidden == highDetail else { return }
        detailed.isHidden = !highDetail
        distant.isHidden = highDetail
    }
}

final class HumanoidMesh {
    private static let headerSize = 20
    private static let stride = 60
    private static let rig: [HumanoidBone] = {
        guard let url = Bundle.main.url(forResource: "HumanoidRig", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bones = try? JSONDecoder().decode([HumanoidBone].self, from: data),
              bones.map(\.name) == HumanoidJoint.allCases else { return [] }
        return bones
    }()
    private static let cache: [String: HumanoidMesh] = {
        guard !rig.isEmpty else { return [:] }
        let names = Outfit.allCases.flatMap { [$0.rawValue, $0.rawValue + "-distant"] }
        return Dictionary(uniqueKeysWithValues: names.compactMap { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: "vipmesh"),
                  let data = try? Data(contentsOf: url),
                  let mesh = HumanoidMesh(data: data) else { return nil }
            return (name, mesh)
        })
    }()


    private let geometry: SCNGeometry
    private let weights: SCNGeometrySource
    private let indices: SCNGeometrySource

    private init?(data: Data) {
        guard data.count >= Self.headerSize,
              data.prefix(8) == Data("VIPACT01".utf8) else { return nil }
        func number(at offset: Int) -> Int {
            data.withUnsafeBytes { bytes in
                Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            }
        }

        let vertexCount = number(at: 8)
        let boneCount = number(at: 12)
        let materialCount = number(at: 16)
        let vertexEnd = Self.headerSize + vertexCount * Self.stride
        guard (1...25_000).contains(vertexCount), boneCount == Self.rig.count, materialCount == 2,
              vertexEnd <= data.count else { return nil }
        let vertices = data.subdata(in: Self.headerSize..<vertexEnd)
        func source(_ semantic: SCNGeometrySource.Semantic, _ offset: Int, _ components: Int,
                    floats: Bool = true) -> SCNGeometrySource {
            SCNGeometrySource(data: vertices, semantic: semantic, vectorCount: vertexCount,
                              usesFloatComponents: floats, componentsPerVector: components,
                              bytesPerComponent: floats ? 4 : 1, dataOffset: offset, dataStride: Self.stride)
        }

        var elements: [SCNGeometryElement] = []
        var offset = vertexEnd
        for _ in 0..<materialCount {
            guard offset + 4 <= data.count else { return nil }
            let triangleCount = number(at: offset)
            offset += 4
            let end = offset + triangleCount * 12
            guard triangleCount > 0, end <= data.count else { return nil }
            let faces = data.subdata(in: offset..<end)
            elements.append(SCNGeometryElement(data: faces, primitiveType: .triangles,
                                               primitiveCount: triangleCount, bytesPerIndex: 4))
            offset = end
        }
        guard offset == data.count else { return nil }
        geometry = SCNGeometry(sources: [source(.vertex, 0, 3), source(.normal, 12, 3), source(.color, 24, 4)],
                               elements: elements)
        weights = source(.boneWeights, 40, 4)
        indices = source(.boneIndices, 56, 4, floats: false)
        geometry.materials = [Self.material(shiny: false), Self.material(shiny: true)]
        geometry.boundingBox = (SCNVector3(-0.63, -0.16, -1.05), SCNVector3(0.63, 1.98, 0.72))
    }

    static func mount(_ outfit: Outfit, on parent: SCNNode) -> MountedHumanoid? {
        guard let mesh = cache[outfit.rawValue] else { return nil }
        let skeleton = SCNNode()
        skeleton.name = "Humanoid skeleton"
        parent.addChildNode(skeleton)

        var joints: [HumanoidJoint: SCNNode] = [:]
        var positions: [HumanoidJoint: SIMD3<Float>] = [:]
        var bones: [SCNNode] = []
        var bindTransforms: [NSValue] = []
        for bone in rig {
            let node = SCNNode()
            node.name = bone.name.rawValue
            let parentPosition = bone.parent.flatMap { positions[$0] } ?? .zero
            node.simdPosition = bone.position - parentPosition
            let parentNode = bone.parent.flatMap { joints[$0] } ?? skeleton
            parentNode.addChildNode(node)
            joints[bone.name] = node
            positions[bone.name] = bone.position
            bones.append(node)
            let p = bone.position
            bindTransforms.append(NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-p.x, -p.y, -p.z)))
        }

        let detailed = mesh.node(bones: bones, bindTransforms: bindTransforms, skeleton: skeleton)
        let distant = cache[outfit.rawValue + "-distant"]?.node(
            bones: bones, bindTransforms: bindTransforms, skeleton: skeleton
        )
        detailed.name = outfit.rawValue
        parent.addChildNode(detailed)
        if let distant {
            distant.isHidden = true
            distant.castsShadow = false
            parent.addChildNode(distant)
        }
        return MountedHumanoid(joints: joints, detailed: detailed, distant: distant)
    }

    private func node(bones: [SCNNode], bindTransforms: [NSValue], skeleton: SCNNode) -> SCNNode {
        let model = SCNNode(geometry: geometry)
        let skinner = SCNSkinner(baseGeometry: geometry, bones: bones,
                                boneInverseBindTransforms: bindTransforms,
                                boneWeights: weights, boneIndices: indices)
        skinner.skeleton = skeleton
        model.skinner = skinner
        return model
    }

    private static func material(shiny: Bool) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = UIColor.white
        material.specular.contents = UIColor(white: shiny ? 0.37 : 0.13, alpha: 1)
        material.shininess = shiny ? 0.65 : 0.25
        return material
    }
}
