import CoreImage
import CoreImage.CIFilterBuiltins
import SpriteKit
import UIKit

/// How a morph looks. Until hand-drawn Shadow/Cloud art exists, the normal art is recolored in code:
/// Shadow = deep charcoal-violet, Cloud = soft white, keeping the line work and shading.
enum MorphLook {
    private static let context = CIContext()

    static func recolor(_ image: UIImage, morph: Morph?) -> UIImage {
        guard let morph, let input = CIImage(image: image) else { return image }
        let mono = CIFilter.colorMonochrome()
        mono.inputImage = input
        mono.intensity = 1
        let controls = CIFilter.colorControls()
        switch morph {
        case .shadow, .starlit:
            mono.color = CIColor(red: 0.42, green: 0.38, blue: 0.55)
            controls.brightness = -0.22
            controls.contrast = 1.25
            controls.saturation = 0.9
        case .cloud:
            mono.color = CIColor(red: 1.0, green: 0.97, blue: 0.95)
            controls.brightness = 0.16
            controls.contrast = 0.85
            controls.saturation = 0.6
        }
        controls.inputImage = mono.outputImage
        guard let out = controls.outputImage,
              let cg = context.createCGImage(out, from: input.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}

/// A coarse lookup of where a part image is solid, for placing stars on the body.
struct AlphaMask {
    let width: Int, height: Int
    private let alpha: [UInt8]
    /// Bounding box of the solid pixels, in 0...1 image coordinates (y down).
    let bounds: CGRect

    init?(image: UIImage, size: Int = 128) {
        guard let cg = image.cgImage else { return nil }
        width = size; height = size
        var data = [UInt8](repeating: 0, count: size * size)
        let drawn: Bool = data.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: size, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            // CoreGraphics' origin is bottom-left; flip so row 0 is the top of the image.
            ctx.translateBy(x: 0, y: CGFloat(size))
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return nil }
        alpha = data
        var minX = size, minY = size, maxX = 0, maxY = 0
        for y in 0..<size { for x in 0..<size where data[y * size + x] > 200 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX > minX, maxY > minY else { return nil }
        bounds = CGRect(x: CGFloat(minX) / CGFloat(size), y: CGFloat(minY) / CGFloat(size),
                        width: CGFloat(maxX - minX) / CGFloat(size), height: CGFloat(maxY - minY) / CGFloat(size))
    }

    /// Is the image solid at (u, v) in 0...1 coordinates (y down)? Checks a small neighborhood
    /// so stars don't sit right on the outline.
    func isSolid(_ u: CGFloat, _ v: CGFloat) -> Bool {
        let cx = Int(u * CGFloat(width)), cy = Int(v * CGFloat(height))
        for dy in -3...3 { for dx in -3...3 {
            let x = cx + dx, y = cy + dy
            guard x >= 0, y >= 0, x < width, y < height, alpha[y * width + x] > 200 else { return false }
        } }
        return true
    }
}

/// Twinkling star freckles for a Starlit Eclipse, laid over the body.
final class StarFrecklesNode: SKNode {
    init(stars: [StarPattern.Star], mask: AlphaMask, canvas: CGFloat) {
        super.init()
        for star in stars {
            // Map the star into the body's solid area (canvas coords, y up, centered).
            let u = mask.bounds.minX + CGFloat(star.x) * mask.bounds.width
            let v = mask.bounds.minY + CGFloat(star.y) * mask.bounds.height
            guard star.bright || mask.isSolid(u, v) else { continue }
            let r = CGFloat(star.size) * (star.bright ? 11 : 7)
            let dot = SKShapeNode(circleOfRadius: r)
            dot.fillColor = UIColor(white: 1, alpha: star.bright ? 0.95 : 0.8)
            dot.strokeColor = .clear
            dot.glowWidth = r * 0.8
            dot.position = CGPoint(x: u * canvas - canvas / 2, y: canvas / 2 - v * canvas)
            dot.alpha = 0.5
            let period = Double.random(in: 1.2...3.0)
            dot.run(.repeatForever(.sequence([
                .fadeAlpha(to: 1.0, duration: period / 2),
                .fadeAlpha(to: 0.35, duration: period / 2),
            ])))
            // A slow drift so the stars seem to float.
            let dx = CGFloat.random(in: -5...5), dy = CGFloat.random(in: -5...5)
            dot.run(.repeatForever(.sequence([
                .moveBy(x: dx, y: dy, duration: period * 1.5),
                .moveBy(x: -dx, y: -dy, duration: period * 1.5),
            ])))
            addChild(dot)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
