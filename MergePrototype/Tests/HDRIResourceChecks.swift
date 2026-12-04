import Foundation
import ImageIO
import RealityKit

@main
struct HDRIResourceChecks {
    @MainActor static func main() async throws {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MERGE_HDRI_DIRECTORY"]!, isDirectory: true)
        precondition(AppModel.HDRI.allCases.map(\.rawValue) == ["Day", "Night", "Galaxy"])
        precondition(AppModel().scaledBackground == .day)
        precondition(AppModel.ScaledBackground.system.hdri == nil)
        precondition(AppModel.ScaledBackground.allCases.compactMap(\.hdri) == AppModel.HDRI.allCases)
        for hdri in AppModel.HDRI.allCases {
            try await check(hdri, folder: folder)
        }
        print("PASS: Day / Night / Galaxy labels, defaults, 4K textures and 512-face HDR lighting")
    }

    @MainActor static func check(_ hdri: AppModel.HDRI, folder: URL) async throws {
        let url = folder.appendingPathComponent(hdri.resourceName + ".skybox", isDirectory: true)
            .appendingPathComponent(hdri.resourceName + ".exr")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldAllowFloat: true] as CFDictionary) else {
            fatalError("Cannot decode \(hdri.rawValue)")
        }
        precondition(image.width == 4096 && image.height == 2048)
        let texture = try await TextureResource(contentsOf: url, withName: hdri.resourceName, options: .init(semantic: .hdrColor))
        precondition(texture.width == 4096 && texture.height == 2048, "Background must retain source resolution")
        let cube = try await TextureResource(cubeFromEquirectangular: image, named: hdri.resourceName + "-light", quality: .normal, faceSize: 512, options: .init(semantic: .hdrColor))
        precondition(cube.width == 512 && cube.height == 512)
        let lighting = try await EnvironmentResource(cube: cube, options: .init())
        let light = Entity()
        light.components.set(ImageBasedLightComponent(source: .single(lighting), intensityExponent: 1))
        precondition(light.components.has(ImageBasedLightComponent.self))
        var material = UnlitMaterial(texture: texture)
        material.faceCulling = .front
        let sky = ModelEntity(mesh: .generateSphere(radius: 60), materials: [material])
        precondition(sky.model != nil)
        print("PASS \(hdri.rawValue): decoded 4096x2048; loaded \(texture.width)x\(texture.height); HDR lighting 512x512; sky material")
    }
}
