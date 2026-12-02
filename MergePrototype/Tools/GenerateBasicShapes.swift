import AppKit
import Foundation
import SceneKit
import simd

@main
struct GenerateBasicShapes {
    static func weldedGeometry(_ primitive: SCNGeometry) -> SCNGeometry {
        let source = primitive.sources(for: .vertex)[0]
        let vertices = source.data.withUnsafeBytes { bytes in
            (0..<source.vectorCount).map { index -> SCNVector3 in
                let values = (0..<3).map { component -> Float in
                    let offset = source.dataOffset + index * source.dataStride + component * source.bytesPerComponent
                    let value = source.bytesPerComponent == 4 ? Double(bytes.loadUnaligned(fromByteOffset: offset, as: Float.self)) : bytes.loadUnaligned(fromByteOffset: offset, as: Double.self)
                    // Procedural faces can differ by ~1e-7 at shared seams.
                    return Float((value * 1_000_000).rounded() / 1_000_000)
                }
                return SCNVector3(values[0], values[1], values[2])
            }
        }
        return SCNGeometry(sources: [.init(vertices: vertices)] + primitive.sources.filter { $0.semantic != .vertex }, elements: primitive.elements)
    }

    static func triangles(_ points: [SIMD3<Float>], _ indices: [Int]) -> SCNGeometry {
        let center = points.reduce(SIMD3<Float>.zero, +) / Float(points.count)
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        for i in stride(from: 0, to: indices.count, by: 3) {
            var p = (0..<3).map { points[indices[i + $0]] }
            var normal = simd_normalize(simd_cross(p[1] - p[0], p[2] - p[0]))
            if simd_dot(normal, (p[0] + p[1] + p[2]) / 3 - center) < 0 {
                p.swapAt(1, 2)
                normal = -normal
            }
            vertices += p.map { SCNVector3($0.x, $0.y, $0.z) }
            normals += Array(repeating: SCNVector3(normal.x, normal.y, normal.z), count: 3)
        }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)],
                           elements: [.init(indices: (0..<Int32(vertices.count)).map { $0 }, primitiveType: .triangles)])
    }

    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let sphere = SCNSphere(radius: 0.5); sphere.segmentCount = 32
        let cylinder = SCNCylinder(radius: 0.5, height: 1); cylinder.radialSegmentCount = 32
        let cone = SCNCone(topRadius: 0, bottomRadius: 0.5, height: 1); cone.radialSegmentCount = 32
        let capsule = SCNCapsule(capRadius: 0.3, height: 1); capsule.radialSegmentCount = 32; capsule.capSegmentCount = 12
        let torus = SCNTorus(ringRadius: 0.36, pipeRadius: 0.14); torus.ringSegmentCount = 32; torus.pipeSegmentCount = 16
        let prism = triangles([[-0.5,-0.5,-0.5],[0.5,-0.5,-0.5],[0,0.5,-0.5],[-0.5,-0.5,0.5],[0.5,-0.5,0.5],[0,0.5,0.5]],
                              [0,2,1, 3,4,5, 0,1,4, 0,4,3, 1,2,5, 1,5,4, 2,0,3, 2,3,5])
        let tetrahedron = triangles([[0,0.5,0],[-0.5,-0.5,-0.288675],[0.5,-0.5,-0.288675],[0,-0.5,0.57735]],
                                    [0,1,2, 0,2,3, 0,3,1, 1,3,2])
        let shapes: [(String, SCNGeometry)] = [
            ("shape_box", SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)),
            ("shape_sphere", sphere), ("shape_cylinder", cylinder), ("shape_cone", cone),
            ("shape_pyramid", SCNPyramid(width: 1, height: 1, length: 1)),
            ("shape_prism", prism), ("shape_capsule", capsule), ("shape_torus", torus),
            ("shape_cuboid", SCNBox(width: 1, height: 0.6, length: 0.5, chamferRadius: 0)),
            ("shape_tetrahedron", tetrahedron)
        ]
        for (name, primitive) in shapes {
            // Bake procedural primitives to an explicit mesh before USD export.
            let geometry = weldedGeometry(primitive)
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = NSColor.white
            material.roughness.contents = 0.65
            material.metalness.contents = 0.0
            // SceneKit's USD converter indexes cap/side material slots directly.
            geometry.materials = Array(repeating: material, count: max(6, geometry.elements.count))
            let scene = SCNScene()
            let node = SCNNode(geometry: geometry); node.name = name
            scene.rootNode.addChildNode(node)
            let url = output.appendingPathComponent(name + ".usdz")
            guard scene.write(to: url, options: nil, delegate: nil, progressHandler: nil) else {
                throw NSError(domain: "BasicShapes", code: 1, userInfo: [NSLocalizedDescriptionKey: "USDZ export failed: \(name)"])
            }
            print("Generated \(url.lastPathComponent)")
        }
    }
}
