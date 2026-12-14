import SwiftUI
import UIKit

/// Egg art lives in the app bundle under Eggs/ (512×512, egg centered, same baseline for all).
enum EggArt {
    static func fileName(_ kind: Egg.Kind) -> String {
        switch kind {
        case .starter(let pattern): return "starter_\(pattern % 3 + 1)"
        case .gift: return "gift"
        case .pairing: return exists("hybrid_egg") ? "hybrid_egg" : "starter_2"
        }
    }

    static func exists(_ name: String) -> Bool {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Eggs") != nil
    }

    static func image(_ name: String) -> Image {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Eggs"),
           let ui = UIImage(contentsOfFile: url.path) {
            return Image(uiImage: ui)
        }
        return Image(systemName: "oval.portrait.fill")
    }

    /// Crack overlay for a given hatch progress: none below 50%, then light, medium, heavy.
    static func crackLevel(_ progress: Double) -> Int {
        switch progress {
        case ..<0.5: return 0
        case ..<0.75: return 1
        case ..<0.9: return 2
        default: return 3
        }
    }
}

extension EggArt {
    /// The crack overlay that fits this egg (narrower eggs have their own; others share crack_N).
    static func crackName(_ level: Int, _ kind: Egg.Kind) -> String {
        let fitted = "crack_\(level)_\(fileName(kind))"
        return exists(fitted) ? fitted : "crack_\(level)"
    }
}

/// Light leaking out through an egg's cracks: the crack art reused as a mask for a glow. Lay it over an
/// EggView of the same size. `intensity` 0...1.
struct EggCrackGlow: View {
    let kind: Egg.Kind
    var progress: Double
    var color: Color
    var intensity: Double

    var body: some View {
        let level = EggArt.crackLevel(progress)
        ZStack {
            if level > 0, intensity > 0 {
                let name = EggArt.crackName(level, kind)
                // A wide soft bloom, a tight glow, then a white-hot core along the crack itself.
                color.mask(EggArt.image(name).resizable().scaledToFit()).blur(radius: 12)
                color.mask(EggArt.image(name).resizable().scaledToFit()).blur(radius: 4)
                Color.white.mask(EggArt.image(name).resizable().scaledToFit()).opacity(0.9)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .opacity(min(1, intensity))
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct EggView: View {
    let kind: Egg.Kind
    /// 0...1 hatch progress; cracks show from 50%.
    var progress: Double = 0
    /// Rock gently (used when close to hatching).
    var wobble: Bool = false

    @State private var tilt = false

    var body: some View {
        ZStack {
            EggArt.image(EggArt.fileName(kind)).resizable().scaledToFit()
            let level = EggArt.crackLevel(progress)
            if level > 0 {
                // Narrower eggs have their own fitted cracks (crack_2_egg_rare); others share crack_2.
                let fitted = "crack_\(level)_\(EggArt.fileName(kind))"
                EggArt.image(EggArt.exists(fitted) ? fitted : "crack_\(level)").resizable().scaledToFit()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        // Rock around the egg's bottom (the art's baseline is ~80% down the canvas).
        .rotationEffect(.degrees(wobble ? (tilt ? 6 : -6) : 0), anchor: UnitPoint(x: 0.5, y: 0.8))
        .onAppear {
            if wobble {
                withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) { tilt = true }
            }
        }
    }
}

/// The two shell halves used for the hatch pop.
struct EggShellHalves: View {
    let kind: Egg.Kind
    /// 0 = closed, 1 = fully burst apart.
    var burst: Double

    var body: some View {
        let name = EggArt.fileName(kind)
        ZStack {
            EggArt.image(EggArt.exists("shell_bottom_\(name)") ? "shell_bottom_\(name)" : "shell_bottom").resizable().scaledToFit()
                .offset(y: 40 * burst)
                .opacity(1 - burst * 0.8)
            EggArt.image(EggArt.exists("shell_top_\(name)") ? "shell_top_\(name)" : "shell_top").resizable().scaledToFit()
                .rotationEffect(.degrees(-35 * burst))
                .offset(x: -60 * burst, y: -160 * burst)
                .opacity(1 - burst)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
