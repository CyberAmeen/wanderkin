import AVFoundation
import SpriteKit
import SwiftUI
import UIKit

/// Makes a short vertical (9:16) video of a hatch to share: the egg shakes and cracks, pops,
/// and the new Wanderkin hops out, with its name, rarity and the Wanderkin logo.
///
/// How it works: the creature is posed frame by frame with the same rig and animations as the game,
/// snapshotted from an off-screen SpriteKit view, and drawn with the egg, text and background
/// into each video frame. The frames are encoded to an H.264 .mp4 in the temporary folder.
@MainActor
enum HatchClip {
    static let size = CGSize(width: 1080, height: 1920)
    static let fps: Int32 = 30
    static let duration = 5.5
    /// When the egg pops.
    static let popTime = 2.0

    enum ClipError: Error { case noArt, writerFailed }

    static func render(kin: Wanderkin, progress: ((Double) -> Void)? = nil) async throws -> URL {
        guard let art = CreatureLibrary.artSpecies(for: kin.species) else { throw ClipError.noArt }
        let spec = try CreatureLibrary.loadSpec(art)
        let rig = try CreatureLibrary.loadRig(spec.rig)
        let textures = try CreatureLibrary.textures(for: spec, rig: rig, morph: kin.morph,
                                                     coat: CreatureLibrary.usableCoat(kin.coat, species: kin.species, art: art), maxPixels: 768)
        let creature = CreatureNode(spec: spec, rig: rig, textures: textures)
        if kin.morph == .starlit { creature.addStarFreckles(seed: kin.starSeed ?? 1, constellation: kin.constellation) }
        creature.tintEyes(morph: kin.morph, carried: kin.carried)

        // Off-screen SpriteKit view, used only to snapshot the posed creature.
        let canvas = CGFloat(spec.canvas)
        let scene = SKScene(size: CGSize(width: canvas, height: canvas))
        scene.backgroundColor = .clear
        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let holder = SKNode()
        holder.addChild(creature)
        scene.addChild(holder)
        let view = SKView(frame: CGRect(x: 0, y: 0, width: canvas / 2, height: canvas / 2))
        view.allowsTransparency = true
        view.presentScene(scene)
        scene.isPaused = true
        let crop = CGRect(x: -canvas / 2, y: -canvas / 2, width: canvas, height: canvas)

        let look = Look(kin: kin)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wanderkin-hatch-\(kin.id.uuidString.prefix(8)).mp4")
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        guard writer.canAdd(input) else { throw ClipError.writerFailed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? ClipError.writerFailed }
        writer.startSession(atSourceTime: .zero)

        let frames = Int(duration * Double(fps))
        var started = false
        for i in 0..<frames {
            let t = Double(i) / Double(fps)
            var creatureImage: UIImage?
            if t >= popTime {
                if !started { creature.play(.happy, at: popTime); started = true }
                creature.update(at: t)
                if let tex = view.texture(from: holder, crop: crop) {
                    creatureImage = UIImage(cgImage: tex.cgImage())
                }
            }
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let pool = adaptor.pixelBufferPool else { throw writer.error ?? ClipError.writerFailed }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw ClipError.writerFailed }
            draw(into: buffer, t: t, kin: kin, look: look, creature: creatureImage)
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
            progress?(Double(i + 1) / Double(frames))
            if i % 10 == 0 { await Task.yield() }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? ClipError.writerFailed }
        return url
    }

    // MARK: Drawing

    /// Starlit and mythic hatches use the Night Atlas look; the rest are Storybook.
    struct Look {
        let atlas: Bool
        let bands: [UIColor]
        let text: UIColor
        let muted: UIColor
        let accent: UIColor
        let flash: UIColor
        let rarity: Rarity
        let eggName: String

        init(kin: Wanderkin) {
            rarity = CreatureLibrary.catalog.info(kin.species)?.rarity ?? .common
            atlas = kin.morph == .starlit || rarity == .mythic
            let p = Theme.Palette.self
            let swatches: [Color] = atlas ? [p.indigoDeep, Color(hex: 0x171A44), p.indigo]
                                          : [p.cream, Color(hex: 0xF7DDBE), p.peach]
            bands = swatches.map { UIColor($0) }
            text = UIColor(atlas ? p.starlight : p.ink)
            muted = UIColor(atlas ? p.mist : p.ink.opacity(0.65))
            accent = UIColor(atlas ? p.gold : p.sunset)
            flash = atlas ? UIColor(p.gold) : .white
            eggName = rarity == .mythic && EggArt.exists("mythic_egg") ? "mythic_egg" : EggArt.fileName(kin.fromEgg)
        }
    }

    private static func draw(into buffer: CVPixelBuffer, t: Double, kin: Wanderkin, look: Look, creature: UIImage?) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return }
        // UIKit-style coordinates: origin top-left, y down.
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }

        let W = size.width, H = size.height
        // Background: flat colour bands (no gradients), plus stars for the Atlas.
        let bandH = H * 0.62 / CGFloat(look.bands.count)
        for (i, c) in look.bands.enumerated() {
            c.setFill()
            UIRectFill(CGRect(x: 0, y: CGFloat(i) * bandH, width: W, height: i == look.bands.count - 1 ? H : bandH + 1))
        }
        if look.atlas {
            var rng = SeededRandom(seed: kin.starSeed ?? 11)
            for k in 0..<90 {
                let x = Double.random(in: 0...1, using: &rng) * W, y = Double.random(in: 0...0.6, using: &rng) * H
                let r = Double.random(in: 1.5...4.5, using: &rng)
                let phase = Double.random(in: 0...6.28, using: &rng)
                let a = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.2 + phase))
                (k % 4 == 0 ? look.accent : UIColor(Theme.Palette.starlight)).withAlphaComponent(a).setFill()
                UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
            }
        }
        // Ground: a flat sage (or night) band the animal stands on.
        let groundY = H * 0.62
        UIColor(look.atlas ? Color(hex: 0x1B1F44) : Theme.Palette.sage).setFill()
        UIRectFill(CGRect(x: 0, y: groundY, width: W, height: H - groundY))
        UIColor(look.atlas ? Theme.Palette.gold.opacity(0.6) : Theme.Palette.ink).setFill()
        UIRectFill(CGRect(x: 0, y: groundY - 3, width: W, height: look.atlas ? 2 : 6))

        // Egg: shakes harder as cracks spread, then pops.
        let eggSize: CGFloat = 620
        let eggRect = CGRect(x: (W - eggSize) / 2, y: groundY - eggSize * 0.82, width: eggSize, height: eggSize)
        let pivot = CGPoint(x: eggRect.midX, y: eggRect.minY + eggSize * 0.8)
        if t < popTime {
            let angle = sin(t * .pi * 2 * 3.2) * (3 + 9 * t / popTime) * .pi / 180
            ctx.saveGState()
            ctx.translateBy(x: pivot.x, y: pivot.y)
            ctx.rotate(by: angle)
            ctx.translateBy(x: -pivot.x, y: -pivot.y)
            eggImage(look.eggName)?.draw(in: eggRect)
            let level = t < 0.5 ? 0 : t < 1.0 ? 1 : t < 1.45 ? 2 : 3
            if level > 0 {
                let fitted = "crack_\(level)_\(look.eggName)"
                eggImage(EggArt.exists(fitted) ? fitted : "crack_\(level)")?.draw(in: eggRect)
            }
            ctx.restoreGState()
        }

        // The Wanderkin pops up with a bouncy overshoot.
        if let creature, t >= popTime {
            let u = min(1, (t - popTime) / 0.4)
            let s = easeOutBack(u)
            let side = W * 0.95 * s
            // The creature canvas is square; its feet sit ~85% down it.
            let rect = CGRect(x: (W - side) / 2, y: groundY - side * 0.86, width: side, height: side)
            creature.draw(in: rect)
        }

        // Shell halves fly apart.
        if t >= popTime && t < popTime + 0.8 {
            let b = (t - popTime) / 0.8
            let bottom = EggArt.exists("shell_bottom_\(look.eggName)") ? "shell_bottom_\(look.eggName)" : "shell_bottom"
            let top = EggArt.exists("shell_top_\(look.eggName)") ? "shell_top_\(look.eggName)" : "shell_top"
            eggImage(bottom)?.draw(in: eggRect.offsetBy(dx: 0, dy: 90 * b), blendMode: .normal, alpha: 1 - b)
            ctx.saveGState()
            ctx.translateBy(x: pivot.x - 140 * b, y: pivot.y - 380 * b)
            ctx.rotate(by: -0.7 * b)
            ctx.translateBy(x: -pivot.x, y: -pivot.y)
            eggImage(top)?.draw(in: eggRect, blendMode: .normal, alpha: 1 - b)
            ctx.restoreGState()
        }

        // Flash at the pop.
        let flashA = max(0, 1 - abs(t - popTime) / 0.25)
        if flashA > 0 {
            look.flash.withAlphaComponent(0.85 * flashA).setFill()
            UIBezierPath(ovalIn: CGRect(x: W / 2 - 520, y: pivot.y - 700, width: 1040, height: 900)).fill()
        }

        // Words: fade in after the pop.
        let textA = min(1, max(0, (t - popTime - 0.5) / 0.4))
        let speciesName = CreatureLibrary.title(for: kin)
        if textA > 0 {
            let name = kin.name ?? speciesName
            drawText(look.atlas ? name.uppercased() : name, font: headingFont(look, 112), color: look.text.withAlphaComponent(textA),
                     y: 200, kern: look.atlas ? 6 : 0)
            if kin.name != nil {
                drawText(speciesName, font: UIFont(name: "Nunito-Bold", size: 54) ?? .boldSystemFont(ofSize: 54),
                         color: look.muted.withAlphaComponent(textA), y: 350)
            }
            // Rarity chip.
            let chip = look.rarity.title.uppercased()
            let font = UIFont(name: "Nunito-ExtraBold", size: 40) ?? .boldSystemFont(ofSize: 40)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .kern: 4]
            let w = (chip as NSString).size(withAttributes: attrs).width + 70
            let chipRect = CGRect(x: (W - w) / 2, y: 440, width: w, height: 76)
            let path = UIBezierPath(roundedRect: chipRect, cornerRadius: 38)
            look.accent.withAlphaComponent(look.atlas ? 0.15 * textA : textA).setFill()
            path.fill()
            (look.atlas ? look.accent : UIColor(Theme.Palette.ink)).withAlphaComponent(textA).setStroke()
            path.lineWidth = look.atlas ? 2 : 5
            path.stroke()
            drawText(chip, font: font, color: (look.atlas ? look.accent : UIColor(Theme.Palette.cream)).withAlphaComponent(textA),
                     y: chipRect.minY + 12, kern: 4)
            if let parents = kin.parentSpecies, parents.count == 2 {
                drawText("\(CreatureLibrary.displayName(for: parents[0])) + \(CreatureLibrary.displayName(for: parents[1]))",
                         font: UIFont(name: "Nunito-Bold", size: 46) ?? .systemFont(ofSize: 46),
                         color: UIColor(look.atlas ? Theme.Palette.starlight : Theme.Palette.cream).withAlphaComponent(textA),
                         y: groundY + 120)
            }
        } else if t < popTime {
            drawText("Something's hatching…", font: headingFont(look, 76), color: look.muted, y: 260)
        }

        // Small logo at the bottom.
        drawText(look.atlas ? "WANDERKIN" : "Wanderkin", font: headingFont(look, 64),
                 color: UIColor(look.atlas ? Theme.Palette.gold : Theme.Palette.cream), y: H - 200, kern: look.atlas ? 10 : 1)
    }

    private static var eggCache: [String: UIImage] = [:]
    private static func eggImage(_ name: String) -> UIImage? {
        if let img = eggCache[name] { return img }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Eggs"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        eggCache[name] = img
        return img
    }

    private static func headingFont(_ look: Look, _ size: CGFloat) -> UIFont {
        UIFont(name: look.atlas ? "Marcellus-Regular" : "Fraunces-SemiBold", size: size) ?? .boldSystemFont(ofSize: size)
    }

    private static func drawText(_ s: String, font: UIFont, color: UIColor, y: CGFloat, kern: CGFloat = 0) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: para, .kern: kern]
        (s as NSString).draw(in: CGRect(x: 60, y: y, width: size.width - 120, height: font.lineHeight * 1.3), withAttributes: attrs)
    }

    private static func easeOutBack(_ u: Double) -> Double {
        let c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(u - 1, 3) + c1 * pow(u - 1, 2)
    }
}
