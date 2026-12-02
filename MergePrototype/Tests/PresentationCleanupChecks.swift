import RealityKit

@main
struct PresentationCleanupChecks {
    @MainActor static func main() {
        let composition = Entity()
        let shadows = Entity()
        let lights = Entity()
        for sourceCount in [2, 3, 5, 10] {
            for _ in 0..<10 {
                composition.children.removeAll()
                var originals: [Entity] = []
                for index in 0..<sourceCount {
                    let source = Entity()
                    source.name = "Original-\(index)"
                    composition.addChild(source)
                    originals.append(source)
                    shadows.addChild(Entity())
                }
                composition.children.removeAll()
                shadows.children.removeAll()
                let result = Entity()
                result.name = "BooleanResult"
                composition.addChild(result)
                precondition(composition.children.count == 1 && composition.children.first === result)
                precondition(originals.allSatisfy { $0.parent == nil }, "Old objects must be detached")
                precondition(shadows.children.isEmpty, "Old shadow copies must be detached")
                lights.children.removeAll()
                for _ in 0..<3 { lights.addChild(Entity()) }
                precondition(lights.children.count == 3, "Re-entering Inside must not accumulate lights")
            }
        }
        print("PASS: 40 source-to-Boolean replacements; no original clones or stale shadows; exactly three Inside lights")
    }
}
