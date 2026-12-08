import SpriteKit
import UIKit

enum CreatureLoadError: Error, CustomStringConvertible {
    case missingFile(String)
    case missingPart(String)
    var description: String {
        switch self {
        case .missingFile(let f): return "Missing file in app bundle: \(f)"
        case .missingPart(let p): return "Missing part image: \(p)"
        }
    }
}

/// Reads rigs and animals out of the app bundle.
/// Layout: Rigs/<rig>.json and Creatures/<name>/{creature.json, body.png, head.png, ...}
enum CreatureLibrary {
    /// Every animal folder under Creatures/ in the bundle, sorted.
    static var availableCreatures: [String] {
        guard let url = Bundle.main.url(forResource: "Creatures", withExtension: nil),
              let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return [] }
        return names.filter { !$0.hasPrefix(".") }.sorted()
    }

    /// The name shown in the UI ("Ember Fox"), falling back to the folder name.
    static func displayName(for name: String) -> String {
        (try? loadSpec(name).displayName) ?? name.capitalized
    }

    static func loadRig(_ id: String) throws -> RigDefinition {
        try decode(RigDefinition.self, resource: id, subdirectory: "Rigs")
    }

    static func loadSpec(_ name: String) throws -> CreatureSpec {
        try decode(CreatureSpec.self, resource: "creature", subdirectory: "Creatures/\(name)")
    }

    static func textures(for spec: CreatureSpec, rig: RigDefinition) throws -> [Part: SKTexture] {
        var result: [Part: SKTexture] = [:]
        for part in rig.drawOrder {
            guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png",
                                            subdirectory: "Creatures/\(spec.name)"),
                  let image = UIImage(contentsOfFile: url.path) else {
                if rig.isOptional(part) { continue }
                throw CreatureLoadError.missingPart("\(spec.name)/\(part.rawValue).png")
            }
            let texture = SKTexture(image: image)
            texture.filteringMode = .linear
            result[part] = texture
        }
        return result
    }

    private static func decode<T: Decodable>(_ type: T.Type, resource: String, subdirectory: String) throws -> T {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json", subdirectory: subdirectory) else {
            throw CreatureLoadError.missingFile("\(subdirectory)/\(resource).json")
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
}
