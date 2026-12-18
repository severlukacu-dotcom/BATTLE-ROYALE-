import SceneKit
import UIKit

final class ArenaLandscape {
    private let foliage: [(center: Point, node: SCNNode)]
    private var lastFocus: Point?
    private let sun: SCNLight
    private var ultraShadows: Bool?
    private var inCombat = false

    init(arena: Arena, scene: SCNScene) {
        let frost = arena.id == .frost
        sun = Self.light(scene, frost: frost)
        let root = SCNNode()
        root.name = arena.id.rawValue
        scene.rootNode.addChildNode(root)
        let materials = Dictionary(uniqueKeysWithValues: ArenaMaterial.allCases.map { ($0, Self.material($0)) })
        var small: [(Point, SCNNode)] = []
        for tile in ArenaArt(arena: arena).makeTiles() {
            let group = SCNNode()
            for mesh in tile.meshes {
                let node = SCNNode(geometry: Self.geometry(mesh, material: materials[mesh.material]))
                node.castsShadow = !tile.decoration && mesh.material != .earth &&
                    mesh.material != .water && mesh.material != .road
                group.addChildNode(node)
            }
            root.addChildNode(group)
            if tile.decoration { small.append((tile.center, group)) }
        }
        foliage = small
    }

    func update(around position: Point, busy: Bool) {
        if busy != inCombat {
            inCombat = busy
            tuneShadows()
        }
        if let lastFocus, magnitude(position - lastFocus) < 3.5 { return }
        lastFocus = position
        for tile in foliage {
            // Include the tile's half-diagonal so whole clumps leave the scene at distance.
            tile.node.isHidden = magnitude(tile.center - position) > (inCombat ? 39 : ultraShadows == true ? 49 : 62)
        }
    }

    func useUltraShadowBudget(_ reduced: Bool?) {
        guard ultraShadows != reduced else { return }
        ultraShadows = reduced
        let size: CGFloat = reduced == nil ? 1536 : 1024
        sun.shadowMapSize = CGSize(width: size, height: size)
        tuneShadows()
    }

    private func tuneShadows() {
        sun.shadowSampleCount = inCombat ? 1 : ultraShadows == nil ? 4 : 2
        sun.maximumShadowDistance = inCombat ? 30 : ultraShadows == true ? 40 : 53
        lastFocus = nil
    }

    private static func light(_ scene: SCNScene, frost: Bool) -> SCNLight {
        let skyPrefix = frost ? "FrostSky" : "BasinSky"
        let sky = (0..<6).compactMap { UIImage(named: skyPrefix + String($0)) }
        let horizon = UIColor(hex: frost ? 0xb5c8cb : 0xc9ad89)
        if sky.count == 6 {
            scene.background.contents = sky
        } else {
            scene.background.contents = horizon
        }
        scene.fogColor = horizon
        scene.fogStartDistance = frost ? 55 : 69
        scene.fogEndDistance = 173
        scene.fogDensityExponent = frost ? 1.37 : 1.49

        let light = SCNLight()
        light.type = .directional
        light.color = UIColor(hex: frost ? 0xffe4bb : 0xffd5a0)
        light.intensity = frost ? 1030 : 1140
        light.castsShadow = true
        light.shadowSampleCount = 4
        light.shadowMapSize = CGSize(width: 1536, height: 1536)
        light.shadowRadius = 2.45
        light.shadowColor = UIColor(red: 0.15, green: 0.19, blue: 0.23, alpha: 0.48)
        light.maximumShadowDistance = 53
        let sun = SCNNode()
        sun.light = light
        sun.position = SCNVector3(-53, frost ? 54 : 42, -73)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)

        let fillLight = SCNLight()
        fillLight.type = .ambient
        fillLight.intensity = frost ? 450 : 405
        fillLight.color = UIColor(hex: frost ? 0xb7d2e4 : 0xc7cbda)
        let fill = SCNNode()
        fill.light = fillLight
        scene.rootNode.addChildNode(fill)
        return light
    }

    private static func material(_ surface: ArenaMaterial) -> SCNMaterial {
        let material = SCNMaterial()
        let texture = "Map" + surface.rawValue.capitalized
        material.lightingModel = .blinn
        material.diffuse.contents = UIImage(named: texture) ?? UIColor.white
        material.specular.contents = UIColor(white: surface == .water ? 0.52 : surface == .glass ? 0.32 : 0.08, alpha: 1)
        material.shininess = surface == .water || surface == .glass ? 0.62 : 0.2
        material.isDoubleSided = surface == .leaves
        if let normal = UIImage(named: texture + "Normal") {
            material.normal.contents = normal
            material.normal.intensity = surface == .water ? 0.78 : 0.72
        }
        for property in [material.diffuse, material.normal] {
            property.wrapS = .repeat
            property.wrapT = .repeat
            property.minificationFilter = .linear
            property.magnificationFilter = .linear
            property.mipFilter = .linear
            property.maxAnisotropy = 4
        }
        return material
    }

    private static func geometry(_ mesh: ArenaArtMesh, material: SCNMaterial?) -> SCNGeometry {
        var normals = Array(repeating: ArtVector.zero, count: mesh.vertices.count)
        for triangle in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = Int(mesh.indices[triangle]), b = Int(mesh.indices[triangle + 1]), c = Int(mesh.indices[triangle + 2])
            let origin = mesh.vertices[a].position
            let normal = artCross(mesh.vertices[b].position - origin, mesh.vertices[c].position - origin)
            normals[a] += normal
            normals[b] += normal
            normals[c] += normal
        }
        let positions = mesh.vertices.map { SCNVector3($0.position.x, $0.position.y, $0.position.z) }
        let directions = normals.map { n -> SCNVector3 in
            let normal = artUnit(n)
            return SCNVector3(normal.x, normal.y, normal.z)
        }
        let uv = mesh.vertices.map { CGPoint(x: CGFloat($0.uv.x), y: CGFloat($0.uv.y)) }
        let rgba = mesh.vertices.map { SIMD4<Float>($0.color.x, $0.color.y, $0.color.z, 1) }
        let colorData = rgba.withUnsafeBytes { Data($0) }
        let colors = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: rgba.count,
                                       usesFloatComponents: true, componentsPerVector: 4,
                                       bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let element = SCNGeometryElement(data: mesh.indices.withUnsafeBytes { Data($0) },
                                         primitiveType: .triangles, primitiveCount: mesh.indices.count / 3, bytesPerIndex: 4)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: directions),
                                            SCNGeometrySource(textureCoordinates: uv), colors], elements: [element])
        geometry.firstMaterial = material
        return geometry
    }
}
