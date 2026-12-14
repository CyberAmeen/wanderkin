import SwiftUI

/// Light and air laid over the den scene (it sits above the SpriteKit view and ignores touches):
/// the string lights, window and lantern flicker warmly, shafts of sun lean through the canopy by day,
/// moonlight cools the night, and the edges of the picture fall away slightly so the eye rests on the meadow.
/// Positions are den-canvas pixels (2160×2340, y down), mapped exactly like DenScene maps its art:
/// scaled to cover the view, centred, bottom-aligned.
struct DenAtmosphere: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var time: TimeOfDay
    @State private var shaftsBright = false

    private static let canvas = CGSize(width: 2160, height: 2340)
    private static let bulbs: [(Double, Double)] = [
        (520, 1100), (600, 1110), (705, 1092), (797, 1067), (895, 1020), (1085, 1067),
        (1170, 1110), (1282, 1130), (1387, 1095), (1525, 1147), (1622, 1185),
    ]
    private static let window = CGPoint(x: 1406, y: 1325)
    private static let lantern = CGPoint(x: 936, y: 1373)

    var body: some View {
        let night = time == .night
        let dusk = time == .sunset || time == .dawn
        TimelineView(Ambient.slow(paused: reduceMotion)) { t in
            let now = t.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in drawLights(ctx, size, now, power: night ? 1 : dusk ? 0.75 : 0.4) }
                .blendMode(.plusLighter)
        }
        .overlay {
            // Sun shafts are drawn once; only their brightness breathes (cheap to animate).
            if !night {
                Canvas { ctx, size in drawSunShafts(ctx, size, 0, warm: dusk) }
                    .blendMode(.plusLighter)
                    .opacity(shaftsBright ? 1 : 0.55)
                    .onAppear {
                        guard !reduceMotion, !Ambient.still else { shaftsBright = true; return }
                        withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) { shaftsBright = true }
                    }
            }
        }
        .overlay {
            // Night: a cool wash of moonlight from above.
            if night {
                LinearGradient(colors: [Color(hex: 0x7F9BFF).opacity(0.16), .clear], startPoint: .top, endPoint: .center)
                    .blendMode(.plusLighter)
            }
        }
        .overlay {
            // The edges fall away a little, like a picture-book plate.
            GeometryReader { geo in
                let reach = max(geo.size.width, geo.size.height)
                RadialGradient(colors: [.clear, .clear, Color(hex: night ? 0x03041A : 0x23324A).opacity(night ? 0.5 : 0.26)],
                               center: UnitPoint(x: 0.5, y: 0.62), startRadius: reach * 0.25, endRadius: reach * 0.78)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Den canvas pixel → view point (same cover-and-bottom-align mapping as DenScene).
    private func place(_ x: Double, _ y: Double, _ size: CGSize) -> (CGPoint, Double) {
        let vw = Double(size.width), vh = Double(size.height)
        let cw = Double(Self.canvas.width), ch = Double(Self.canvas.height)
        let scale: Double = max(vw / cw, vh / ch)
        let px: Double = vw / 2 + (x - cw / 2) * scale
        let py: Double = vh - (ch - y) * scale
        return (CGPoint(x: px, y: py), scale)
    }

    private func glow(_ ctx: GraphicsContext, _ c: CGPoint, _ r: Double, _ color: Color, _ a: Double) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(Gradient(colors: [color.opacity(a), color.opacity(a * 0.35), color.opacity(0)]),
                                       center: c, startRadius: 0, endRadius: r))
    }

    private func drawLights(_ ctx: GraphicsContext, _ size: CGSize, _ now: Double, power: Double) {
        let warm = Color(hex: 0xFFC15A)
        for (i, b) in Self.bulbs.enumerated() {
            let (p, scale) = place(b.0, b.1, size)
            let slow = 0.5 + 0.5 * sin(now * (0.9 + Double(i % 4) * 0.23) + Double(i) * 1.9)
            let quick = 0.5 + 0.5 * sin(now * 7.3 + Double(i) * 4.1)
            glow(ctx, p, (power > 0.9 ? 150 : 105) * scale, warm, (0.5 + 0.38 * slow + 0.12 * quick) * power)
        }
        let (w, ws) = place(Double(Self.window.x), Double(Self.window.y), size)
        let hearth = 0.8 + 0.2 * sin(now * 1.3) * sin(now * 0.37)
        glow(ctx, w, (power > 0.9 ? 380 : 230) * ws, Color(hex: 0xFFB13D), 0.7 * hearth * power)
        let (l, ls) = place(Double(Self.lantern.x), Double(Self.lantern.y), size)
        let candle = 0.72 + 0.18 * sin(now * 9.1) * sin(now * 2.3) + 0.1 * sin(now * 15.7)
        glow(ctx, l, (power > 0.9 ? 300 : 170) * ls, Color(hex: 0xFFA63A), 0.8 * candle * power)
        if power > 0.9 {
            // Lamplight spilling across the doorstep and the top of the path.
            let (d, ds) = place(1130, 1640, size)
            ctx.fill(Path(ellipseIn: CGRect(x: d.x - 520 * ds, y: d.y - 150 * ds, width: 1040 * ds, height: 300 * ds)),
                     with: .radialGradient(Gradient(colors: [Color(hex: 0xFF9A3D).opacity(0.3 * hearth), Color(hex: 0xFF9A3D).opacity(0)]),
                                           center: d, startRadius: 0, endRadius: 520 * ds))
        }
    }

    /// Three soft shafts of sun leaning in from the top left, slowly brightening and fading out of step.
    private func drawSunShafts(_ ctx: GraphicsContext, _ size: CGSize, _ now: Double, warm: Bool) {
        let tint = warm ? Color(hex: 0xFFC78A) : Color(hex: 0xFFF6D2)
        let shafts: [(Double, Double, Double)] = [(0.08, 0.16, 0), (0.34, 0.1, 2.2), (0.6, 0.2, 4.1)]
        var layer = ctx
        layer.addFilter(.blur(radius: 18))
        for s in shafts {
            let breathe = 0.75 + 0.25 * sin(now * 0.22 + s.2)
            let x0 = (s.0 - 0.25) * size.width
            let wide = s.1 * size.width
            let lean = size.width * 0.55
            var shaft = Path()
            shaft.move(to: CGPoint(x: x0, y: -40))
            shaft.addLine(to: CGPoint(x: x0 + wide, y: -40))
            shaft.addLine(to: CGPoint(x: x0 + wide * 1.9 + lean, y: size.height * 0.8))
            shaft.addLine(to: CGPoint(x: x0 + lean, y: size.height * 0.8))
            shaft.closeSubpath()
            layer.fill(shaft, with: .linearGradient(Gradient(colors: [tint.opacity(0.16 * breathe), tint.opacity(0)]),
                                                    startPoint: CGPoint(x: x0, y: 0),
                                                    endPoint: CGPoint(x: x0 + lean, y: size.height * 0.8)))
        }
    }
}
