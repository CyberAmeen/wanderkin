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
    /// How much bigger than usual a species is shown, by rarity. Mythics are drawn grander and stand
    /// about a fifth larger in the den, hatch, card and every other view (views still clamp to fit).
    static func presence(for species: String) -> CGFloat {
        catalog.info(species)?.rarity == .mythic ? 1.2 : 1
    }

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

    // Decoded part textures, shared between every view and scene showing the same look (so re-opening the den,
    // a card or the book doesn't decode the PNGs again). NSCache also drops them when memory runs low.
    private final class Box<T> { let value: T; init(_ v: T) { value = v } }
    private static let fullCache: NSCache<NSString, Box<[Part: SKTexture]>> = {
        let c = NSCache<NSString, Box<[Part: SKTexture]>>(); c.countLimit = 6; return c
    }()
    private static let croppedCache: NSCache<NSString, Box<CreatureArt>> = {
        let c = NSCache<NSString, Box<CreatureArt>>(); c.countLimit = 16; return c
    }()
    private static func cacheKey(_ spec: CreatureSpec, _ morph: Morph?, _ coat: String?, _ maxPixels: CGFloat?) -> NSString {
        "\(spec.name)|\(morph?.rawValue ?? "-")|\(coat ?? "-")|\(maxPixels.map { Int($0) } ?? 0)" as NSString
    }

    static func textures(for spec: CreatureSpec, rig: RigDefinition, morph: Morph? = nil, coat: String? = nil,
                         maxPixels: CGFloat? = nil) throws -> [Part: SKTexture] {
        let key = cacheKey(spec, morph, coat, maxPixels)
        if let hit = fullCache.object(forKey: key) { return hit.value }
        let result = try loadTextures(for: spec, rig: rig, morph: morph, coat: coat, maxPixels: maxPixels)
        fullCache.setObject(Box(result), forKey: key)
        return result
    }

    private static func loadTextures(for spec: CreatureSpec, rig: RigDefinition, morph: Morph?, coat: String?,
                                     maxPixels: CGFloat?) throws -> [Part: SKTexture] {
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

    /// Part images cropped to what's actually drawn, plus where each crop sits on the rig canvas.
    /// Cropping lets the den load sharper (bigger) art for the same memory, and draws far fewer empty pixels.
    static func croppedTextures(for spec: CreatureSpec, rig: RigDefinition, morph: Morph? = nil, coat: String? = nil,
                                maxPixels: CGFloat? = nil) throws -> CreatureArt {
        let key = cacheKey(spec, morph, coat, maxPixels)
        if let hit = croppedCache.object(forKey: key) { return hit.value }
        let art = try loadCropped(for: spec, rig: rig, morph: morph, coat: coat, maxPixels: maxPixels)
        croppedCache.setObject(Box(art), forKey: key)
        return art
    }

    private static func loadCropped(for spec: CreatureSpec, rig: RigDefinition, morph: Morph?, coat: String?,
                                    maxPixels: CGFloat?) throws -> CreatureArt {
        var art = CreatureArt()
        let folder = partsFolder(spec.name, coat: coat, morph: morph)
        for part in rig.drawOrder {
            guard let url = Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: folder)
                    ?? Bundle.main.url(forResource: part.rawValue, withExtension: "png", subdirectory: "Creatures/\(spec.name)"),
                  let image = UIImage(contentsOfFile: url.path) else {
                if rig.isOptional(part) { continue }
                throw CreatureLoadError.missingPart("\(spec.name)/\(part.rawValue).png")
            }
            let small = MorphLook.recolor(downscaled(image, maxPixels: maxPixels), morph: morph)
            guard let cg = small.cgImage, let box = alphaBounds(cg) else { continue }
            guard let cropped = cg.cropping(to: box) else { continue }
            let texture = SKTexture(image: UIImage(cgImage: cropped))
            texture.filteringMode = .linear
            // Pixel box -> rig canvas units (y down, like the art).
            let k = CGFloat(spec.canvas) / CGFloat(cg.width)
            art.textures[part] = texture
            art.rects[part] = CGRect(x: box.minX * k, y: box.minY * k, width: box.width * k, height: box.height * k)
        }
        return art
    }

    /// The smallest pixel box holding every non-transparent pixel (with a 2px margin so edges stay soft).
    static func alphaBounds(_ cg: CGImage) -> CGRect? {
        let w = cg.width, h = cg.height
        var alpha = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &alpha, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, minY = h, maxX = -1, maxY = -1
        // The context's first row is the image's top row.
        for y in 0..<h {
            let row = y * w
            var x = 0
            while x < w {
                if alpha[row + x] > 3 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
                x += 1
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let pad = 2
        let x0 = max(0, minX - pad), y0 = max(0, minY - pad)
        let x1 = min(w, maxX + 1 + pad), y1 = min(h, maxY + 1 + pad)
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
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

/// A creature's part textures, cropped, with each crop's rectangle on the rig canvas (canvas units, y down).
struct CreatureArt {
    var textures: [Part: SKTexture] = [:]
    var rects: [Part: CGRect] = [:]
}
