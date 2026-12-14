import SwiftUI
import UIKit

/// Sky events UI (behind the `skyEvents` flag): a moon drawn in its real phase, the Home banner for an
/// event running now, and a calendar of the next three.
enum MoonArt {
    private static var cache: [String: UIImage] = [:]

    /// The moon as the northern hemisphere sees it: waxing lit on the right, waning on the left.
    static func image(phase: Double, diameter: CGFloat) -> UIImage {
        // Round to 1/60 of a cycle so the cache stays small.
        let p = (phase * 60).rounded() / 60
        let key = "\(p)-\(diameter)"
        if let hit = cache[key] { return hit }
        let glow: CGFloat = diameter * 0.35
        let size = CGSize(width: diameter + glow * 2, height: diameter + glow * 2)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            let r = diameter / 2, cx = size.width / 2, cy = size.height / 2
            let lit = (1 - cos(2 * .pi * p)) / 2
            // Soft halo, stronger when fuller.
            let colors = [UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 0.35 * lit + 0.05).cgColor,
                          UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                c.drawRadialGradient(g, startCenter: CGPoint(x: cx, y: cy), startRadius: r * 0.9,
                                     endCenter: CGPoint(x: cx, y: cy), endRadius: r + glow, options: [])
            }
            // Earthshine: the dark side stays faintly visible.
            c.setFillColor(UIColor(red: 0.2, green: 0.22, blue: 0.42, alpha: 1).cgColor) // opaque: hides the painted moon
            c.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: diameter, height: diameter))
            // Lit part: the outer limb on the lit side, back along the terminator ellipse.
            let waxing = p < 0.5
            let k = CGFloat(cos(2 * .pi * p))          // 1 new, 0 quarter, -1 full
            let side: CGFloat = waxing ? 1 : -1
            let path = UIBezierPath()
            let steps = 48
            for i in 0...steps {
                let t = -CGFloat.pi / 2 + CGFloat.pi * CGFloat(i) / CGFloat(steps)
                let pt = CGPoint(x: cx + side * r * cos(t), y: cy + r * sin(t))
                i == 0 ? path.move(to: pt) : path.addLine(to: pt)
            }
            for i in stride(from: steps, through: 0, by: -1) {
                let t = -CGFloat.pi / 2 + CGFloat.pi * CGFloat(i) / CGFloat(steps)
                path.addLine(to: CGPoint(x: cx + side * k * r * cos(t), y: cy + r * sin(t)))
            }
            path.close()
            c.setFillColor(UIColor(red: 1, green: 0.96, blue: 0.82, alpha: 1).cgColor)
            c.addPath(path.cgPath)
            c.fillPath()
            // A few hand-drawn craters on the lit face.
            c.setFillColor(UIColor(red: 0.88, green: 0.83, blue: 0.66, alpha: 0.7).cgColor)
            for (dx, dy, s) in [(-0.3, -0.25, 0.18), (0.25, 0.1, 0.14), (-0.05, 0.38, 0.1)] as [(CGFloat, CGFloat, CGFloat)] {
                let rect = CGRect(x: cx + dx * r - s * r, y: cy + dy * r - s * r, width: 2 * s * r, height: 2 * s * r)
                c.saveGState(); c.addPath(path.cgPath); c.clip(); c.fillEllipse(in: rect); c.restoreGState()
            }
            // Inked outline in a darker shade (house style: no black lines).
            c.setStrokeColor(UIColor(red: 0.55, green: 0.5, blue: 0.75, alpha: 0.9).cgColor)
            c.setLineWidth(max(1.5, diameter * 0.04))
            c.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: diameter, height: diameter))
        }
        cache[key] = img
        return img
    }
}

extension SkyEventKind {
    var symbol: String {
        switch self {
        case .fullMoon: return "moon.fill"
        case .newMoon: return "moon"
        case .meteorShower: return "sparkles"
        case .solarEclipse: return "circle.lefthalf.filled"
        }
    }
}

/// "Tonight: Full Moon" on Home while a sky event runs.
struct SkyEventBanner: View {
    @Environment(\.theme) private var theme
    let kinds: [SkyEventKind]
    let now: Date

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(uiImage: MoonArt.image(phase: SkyCalendar.moonPhase(at: now), diameter: 44))
                .resizable().frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: "In the sky now")
                Text(kinds.map(\.title).joined(separator: " + ")).heading(.title3)
                ForEach(kinds, id: \.self) { k in Text(k.blurb).font(.nunito(.subheadline)) }
            }
            Spacer(minLength: 0)
        }
        .padding().paperCard()
        .accessibilityElement(children: .combine)
    }
}

/// The next three sky events, with the moon tonight.
struct SkyCalendarCard: View {
    @Environment(\.theme) private var theme
    let upcoming: [SkyEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sky calendar").heading(.title3)
            ForEach(Array(upcoming.enumerated()), id: \.offset) { _, e in
                HStack(spacing: 12) {
                    Image(systemName: e.kind.symbol).font(.title3).foregroundStyle(theme.accent).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.kind.title).font(.nunito(.headline, .black))
                        Text(boostLine(e.kind)).font(.nunito(.caption)).foregroundStyle(theme.muted)
                    }
                    Spacer(minLength: 4)
                    Text(e.starts.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.nunito(.subheadline, .bold))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding().paperCard()
    }

    private func boostLine(_ k: SkyEventKind) -> String {
        "\(k.morph.title) odds ×\(Int(k.multiplier))"
    }
}
