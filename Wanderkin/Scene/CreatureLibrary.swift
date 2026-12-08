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

    /// The species catalog (names, rarity, hybrids, recipes) from Data/species.json.
    static let catalog: SpeciesCatalog = {
        guard let url = Bundle.main.url(forResource: "species", withExtension: "json", subdirectory: "Data"),
              let c = try? SpeciesCatalog.load(from: url) else {
            return SpeciesCatalog(base: [], hybrids: [], mythics: [])
        }
        return c
    }()

    /// The name shown in the UI ("Ember Fox").
    static func displayName(for species: String) -> String {
        catalog.info(species)?.name ?? (try? loadSpec(species).displayName) ?? species.capitalized
    }

    static func hasArt(_ species: String) -> Bool {
        Bundle.main.url(forResource: "creature", withExtension: "json", subdirectory: "Creatures/\(species)") != nil
    }

    /// Which art to draw for a species. Hybrids without their own art yet borrow their body parent's;
    /// nil means nothing to draw (e.g. mythics before their art exists).
    static func artSpecies(for species: String) -> String? {
        if hasArt(species) { return species }
        if case let .hybrid(features, body)? = catalog.info(species)?.kind {
            // Unnamed hybrids' art folders are listed in species.json "hybridArt".
            if let folder = catalog.artFolder(features: features, body: body), hasArt(folder) { return folder }
            if hasArt(body) { return body }
        }
        return nil
    }

    static let coatCatalog: CoatCatalog? = {
        guard let url = Bundle.main.url(forResource: "coats", withExtension: "json", subdirectory: "Data"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? CoatCatalog.load(from: data)
    }()

    /// "Calico Cat", "Shadow Fox", "Starlit Owlcat · Orion". A morph replaces the coat.
    static func title(for kin: Wanderkin) -> String {
        var name = displayName(for: kin.species)
        // Hybrid coats are only named once their art exists (otherwise the picture wouldn't match).
        if kin.morph == nil, let coat = coatCatalog?.coat(kin.coat, species: kin.species),
           catalog.info(kin.species)?.kind == .base
            || artSpecies(for: kin.species).map({ partsFolder($0, coat: kin.coat, morph: nil) != "Creatures/\($0)" }) == true {
            name = "\(coat.name) \(name)"
        }
        return kin.title(speciesName: name)
    }

    /// A coat applies unless a hybrid is borrowing its body parent's art (that art has no hybrid coats).
    static func usableCoat(_ coat: String?, species: String, art: String) -> String? {
        art != species && catalog.isBase(art) ? nil : coat
    }

    /// Which folder to load parts from: a coat's own folder when it has art (and no morph hides it).
    static func partsFolder(_ species: String, coat: String?, morph: Morph?) -> String {
        if morph == nil, let coat, Bundle.main.url(forResource: "body", withExtension: "png",
                                                    subdirectory: "Creatures/\(species)/coats/\(coat)") != nil {
            return "Creatures/\(species)/coats/\(coat)"
        }
        return "Creatures/\(species)"
    }

    static func loadRig(_ id: String) throws -> RigDefinition {
        try decode(RigDefinition.self, resource: id, subdirectory: "Rigs")
    }

    static func loadSpec(_ name: String) throws -> CreatureSpec {
        try decode(CreatureSpec.self, resource: "creature", subdirectory: "Creatures/\(name)")
    }

    static func image(_ species: String, part: Part, coat: String? = nil) -> UIImage? {
        guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png",
                                        subdirectory: partsFolder(species, coat: coat, morph: nil))
                ?? Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: "Creatures/\(species)")
        else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    /// Shrink an image so its longest side is at most `maxPixels` (saves memory when many animals share a scene).
    static func downscaled(_ image: UIImage, maxPixels: CGFloat?) -> UIImage {
        guard let maxPixels, let cg = image.cgImage, CGFloat(max(cg.width, cg.height)) > maxPixels else { return image }
        let scale = maxPixels / CGFloat(max(cg.width, cg.height))
        let size = CGSize(width: CGFloat(cg.width) * scale, height: CGFloat(cg.height) * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func textures(for spec: CreatureSpec, rig: RigDefinition, morph: Morph? = nil, coat: String? = nil,
                         maxPixels: CGFloat? = nil) throws -> [Part: SKTexture] {
        var result: [Part: SKTexture] = [:]
        let folder = partsFolder(spec.name, coat: coat, morph: morph)
        for part in rig.drawOrder {
            guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: folder)
                    ?? Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: "Creatures/\(spec.name)"),
                  let image = UIImage(contentsOfFile: url.path) else {
                if rig.isOptional(part) { continue }
                throw CreatureLoadError.missingPart("\(spec.name)/\(part.rawValue).png")
            }
            let texture = SKTexture(image: MorphLook.recolor(downscaled(image, maxPixels: maxPixels), morph: morph))
            texture.filteringMode = .linear
            result[part] = texture
        }
        return result
    }

    /// Where the drawn pixels sit on the canvas (canvas units, y down), across all parts. Cached per species.
    /// Used to fit a creature inside short, wide views so heads and tails are never cut off.
    private static var boundsCache: [String: CGRect] = [:]
    static func contentBounds(species: String, textures: [Part: SKTexture], canvas: CGFloat) -> CGRect {
        if let cached = boundsCache[species] { return cached }
        let grid = 128
        var minX = grid, minY = grid, maxX = -1, maxY = -1
        var pixels = [UInt8](repeating: 0, count: grid * grid * 4)
        for texture in textures.values {
            let cg = texture.cgImage()
            pixels.withUnsafeMutableBytes { buf in
                guard let ctx = CGContext(data: buf.baseAddress, width: grid, height: grid, bitsPerComponent: 8,
                                          bytesPerRow: grid * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                ctx.clear(CGRect(x: 0, y: 0, width: grid, height: grid))
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: grid, height: grid))
            }
            for row in 0..<grid {
                for col in 0..<grid where pixels[(row * grid + col) * 4 + 3] > 24 {
                    // Bitmap rows run top-down in memory, matching canvas y-down.
                    minX = min(minX, col); maxX = max(maxX, col); minY = min(minY, row); maxY = max(maxY, row)
                }
            }
        }
        let unit = canvas / CGFloat(grid)
        let rect = maxX < 0
            ? CGRect(x: 0, y: 0, width: canvas, height: canvas)
            : CGRect(x: CGFloat(minX) * unit, y: CGFloat(minY) * unit,
                     width: CGFloat(maxX - minX + 1) * unit, height: CGFloat(maxY - minY + 1) * unit)
        boundsCache[species] = rect
        return rect
    }

    private static func decode<T: Decodable>(_ type: T.Type, resource: String, subdirectory: String) throws -> T {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json", subdirectory: subdirectory) else {
            throw CreatureLoadError.missingFile("\(subdirectory)/\(resource).json")
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
}
