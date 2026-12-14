import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The trading-card style profile built to be shared (design doc: "Show-off card").
struct CardView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let kinID: UUID

    private var kin: Wanderkin? { store.state.kin.first { $0.id == kinID } }

    /// "Raised by Brave Otter · Night Owl": your Wanderer name and the Passport title you wear.
    private var wandererLine: String? {
        let name = store.state.server?.name
        let title = store.wornTitle
        switch (name, title) {
        case let (n?, t?): return "Raised by \(n) · \(t)"
        case let (n?, nil): return "Raised by \(n)"
        case let (nil, t?): return "Raised by a \(t)"
        default: return nil
        }
    }

    @State private var motion = MotionTilt()
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                if let kin {
                    let foil = Foil.for(rarity: CreatureLibrary.catalog.info(kin.species)?.rarity ?? .common, morph: kin.morph)
                    VStack(spacing: 18) {
                        HStack {
                            Spacer()
                            Button { dismiss() } label: { Image(systemName: "xmark") }
                                .buttonStyle(RoundIconButtonStyle())
                                .accessibilityLabel("Close")
                        }
                        WanderkinCard(kin: kin, balance: store.engine.balance, animated: true, stamps: store.state.stamps ?? [],
                                      wanderer: wandererLine, tilt: reduceMotion ? .zero : CGSize(width: motion.x, height: motion.y))
                            // The card is dealt onto the table: it turns to face you and settles.
                            .rotation3DEffect(.degrees(appeared ? 0 : -24), axis: (x: 0.15, y: 1, z: 0), perspective: 0.55)
                            .scaleEffect(appeared ? 1 : 0.86)
                            .opacity(appeared ? 1 : 0)
                            .background {
                                // The card's own light spilling onto the page behind it.
                                RadialGradient(colors: [foil.glow.opacity(0.3), foil.glow.opacity(0)], center: .center,
                                               startRadius: 40, endRadius: 330)
                                    .scaleEffect(1.35)
                                    .opacity(appeared ? 1 : 0)
                            }
                        HStack(spacing: 12) {
                            if store.awayKin.contains(kin.id) {
                                Label("Out exploring", systemImage: "map").font(.nunito(.headline, .bold)).foregroundStyle(theme.muted)
                            } else if store.state.buddyID != kin.id {
                                Button("Walk with \(kin.name ?? "this one")", systemImage: "figure.walk") {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    store.setBuddy(kin.id)
                                }
                                .buttonStyle(InkButtonStyle(compact: true))
                            } else {
                                Label("Walking buddy", systemImage: "figure.walk").font(.nunito(.headline, .bold)).foregroundStyle(Theme.Palette.gold)
                            }
                            ShareLink(item: CardSnapshot(kin: kin, balance: store.engine.balance, wanderer: wandererLine),
                                      preview: SharePreview(kin.name ?? "Wanderkin", image: Image(systemName: "pawprint"))) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(OutlineButtonStyle())
                        }
                        HatchClipButton(kin: kin)
                        FieldNotesStrip(species: kin.species).environment(\.theme, .atlas)
                        if let t = kin.travels, t.km >= 1 { KinTravelsStrip(travels: t).environment(\.theme, .atlas) }
                    }
                    .padding(.horizontal).padding(.bottom)
                    .padding(.top, 8)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
            }
            .themedPage()
            .toolbar(.hidden, for: .navigationBar)
        }
        // The show-off card always sits in the Starlit Luxe look, day or night.
        .environment(\.theme, .atlas)
        .tint(Theme.Palette.gold)
        .preferredColorScheme(.dark)
        .onAppear {
            motion.start()
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.6, dampingFraction: 0.72)) { appeared = true }
        }
        .onDisappear { motion.stop() }
    }
}

/// The card itself, always in the "Starlit Luxe" style (Amin, Dec 2026): a foil frame whose metal
/// gets richer with rarity, a deep night panel, carved capitals, and a slow holo shimmer.
/// `animated: false` draws a still picture (used for sharing).
struct WanderkinCard: View {
    let kin: Wanderkin
    let balance: GameBalance
    var animated = true
    var stamps: [String] = []
    /// Who raised it and the title they wear (Passport), shown under the stats.
    var wanderer: String? = nil
    /// How the phone is tipped (-1...1 each way): the foil, the scene behind the animal and the card itself lean with it.
    var tilt: CGSize = .zero

    private var info: SpeciesInfo? { CreatureLibrary.catalog.info(kin.species) }
    private var speciesName: String { CreatureLibrary.displayName(for: kin.species) }
    private var rarity: Rarity { info?.rarity ?? .common }
    private var foil: Foil { Foil.for(rarity: rarity, morph: kin.morph) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Group {
                    if kin.morph == nil {
                        DenBackdrop(time: .night, groundRow: 1000, layers: ["sky", "clouds"])
                            .scaleEffect(1.06)
                            .offset(x: -tilt.width * 7, y: -tilt.height * 5)
                    }
                    // Shadow: a dark sun in drifting smoke. Cloud: a pearl morning. Starlit: an eclipse among the stars.
                    CardScene(morph: kin.morph, starSeed: kin.starSeed, animated: animated, tilt: tilt, glow: foil.glow)
                }
                // A soft pool of light the animal stands in (a stage, not a sticker).
                CardSpotlight(color: kin.morph == .cloud ? Color(hex: 0x9DB7E8) : foil.glow)
                if animated {
                    // Feet near the bottom and sized by height, so the animal fills the frame.
                    CreatureView(kin: kin, animation: .idle, widthShare: 1.0, groundShare: 0.36)
                        .offset(x: tilt.width * 5, y: tilt.height * 3)
                } else if let img = CreatureThumbnail.image(species: kin.species, morph: kin.morph, coat: kin.coat) {
                    // Drawn synchronously so the share picture isn't blank.
                    Image(uiImage: img).resizable().scaledToFit().padding(.horizontal, 6).padding(.top, 34).padding(.bottom, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                RarityChip(rarity: rarity).padding(14)
            }
            .frame(height: 340)
            .clipped()
            .overlay(alignment: .bottom) { Rectangle().fill(foil.gradient).frame(height: 1.5) }

            VStack(spacing: 10) {
                Text((kin.name ?? speciesName).uppercased())
                    .font(.custom(Theme.atlasHeavy, size: 30)).tracking(2.5)
                    .foregroundStyle(Theme.Palette.goldLight)
                    .shadow(color: Theme.Palette.gold.opacity(0.4), radius: 12)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("\(kin.stage(balance).title) \(CreatureLibrary.title(for: kin))".uppercased())
                    .font(.custom(Theme.atlasFont, size: 11)).tracking(2.6)
                    .foregroundStyle(foil.accent)
                    .multilineTextAlignment(.center)
                MorphTags(kin: kin, stamps: stamps)
                if let p = kin.personality { PersonalityLine(kin: kin, personality: p, accent: foil.accent) }
                OrnamentRule(color: foil.accent)
                HStack(spacing: 0) {
                    meta(kin.stepsTogether.formatted(), "Steps")
                    meta("\(daysTogether)", daysTogether == 1 ? "Day" : "Days")
                    meta(kin.hatchedAt.formatted(.dateTime.month(.abbreviated).day()), "Hatched")
                }
                if let parents = kin.parentSpecies, parents.count == 2 {
                    HStack(spacing: 14) {
                        parent(parents[0])
                        Twinkle().fill(foil.accent).frame(width: 12, height: 12)
                        parent(parents[1])
                    }
                    .padding(.top, 2)
                }
                if let wanderer {
                    Text(wanderer.uppercased()).font(.custom(Theme.atlasFont, size: 10)).tracking(2)
                        .foregroundStyle(foil.accent.opacity(0.9)).multilineTextAlignment(.center)
                }
                if let note = info?.note {
                    Text(note).font(.nunito(.footnote, .bold)).italic()
                        .foregroundStyle(Theme.Palette.mist).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .background {
            // The plate under the art: night indigo with a faint lift toward the top, like lacquer.
            LinearGradient(colors: [Color(hex: 0x181B45), Color(hex: 0x0E1029)], startPoint: .top, endPoint: .bottom)
        }
        // Rare foils and morphs are holographic: colour slides across the card as the phone tips.
        .overlay { if animated, holo > 0 { HoloSheen(tilt: tilt, strength: holo) } }
        .clipShape(shape)
        .overlay {
            // The metal frame. Its light turns as the phone tips; mythic frames also drift through the rainbow.
            if rarity == .mythic && animated {
                TimelineView(Ambient.smooth()) { t in
                    shape.strokeBorder(foil.gradient(turn: tilt.width * 50), lineWidth: 4)
                        .hueRotation(.degrees(t.date.timeIntervalSinceReferenceDate * 60))
                }
            } else {
                shape.strokeBorder(foil.gradient(turn: tilt.width * 50), lineWidth: 3.5)
            }
        }
        // A bevel: a bright hairline on the outer lip and a darker one inside, so the frame reads as raised metal.
        .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75))
        .overlay(shape.inset(by: 3.5).strokeBorder(Color.black.opacity(0.35), lineWidth: 0.75))
        .overlay(shape.inset(by: 7).strokeBorder(foil.accent.opacity(0.4), lineWidth: 0.75))
        // A glint of light that travels slowly around the foil edge (replaces the old diagonal sweep).
        .overlay { if animated { FoilGlint(shape: shape).allowsHitTesting(false) } }
        // Morphs and mythics glow like neon; the rest get a soft foil glow.
        .modifier(NeonPulse(color: foil.glow, active: kin.morph != nil || rarity == .mythic))
        .shadow(color: foil.glow.opacity(0.35), radius: 16)
        .shadow(color: .black.opacity(0.45), radius: 18, y: 14)
        .rotation3DEffect(.degrees(Double(tilt.width) * 7), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(Double(-tilt.height) * 5), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .environment(\.theme, .atlas)
    }

    /// How holographic the card is: nothing for everyday foils, more for rarer ones and morphs.
    private var holo: Double {
        if kin.morph != nil { return 1 }
        switch rarity {
        case .common, .uncommon: return 0
        case .rare: return 0.6
        case .superRare: return 0.8
        case .mythic: return 1
        }
    }

    private var daysTogether: Int {
        max(1, (Calendar.current.dateComponents([.day], from: kin.hatchedAt, to: Date()).day ?? 0) + 1)
    }

    private func meta(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.nunito(.headline, .black)).foregroundStyle(Theme.Palette.starlight)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label.uppercased()).font(.custom(Theme.atlasFont, size: 9)).tracking(2)
                .foregroundStyle(Theme.Palette.mist)
        }
        .frame(maxWidth: .infinity)
    }

    private func parent(_ species: String) -> some View {
        VStack(spacing: 2) {
            CreatureThumbnail(species: species).frame(width: 64, height: 50)
            Text(CreatureLibrary.displayName(for: species).uppercased())
                .font(.custom(Theme.atlasFont, size: 9)).tracking(1.6).foregroundStyle(Theme.Palette.mist)
        }
    }
}

/// The card's foil: the metal of its frame. Rarer means richer (bronze, silver, gold, rose gold,
/// prismatic), and morphs get their own metal.
struct Foil {
    let colors: [Color]
    let accent: Color
    let glow: Color

    var gradient: AngularGradient { gradient(turn: 0) }
    /// The same metal with its highlights turned by `turn` degrees (the card tipping in the light).
    func gradient(turn: Double) -> AngularGradient {
        AngularGradient(colors: colors + [colors[0]], center: .center, angle: .degrees(turn))
    }

    static func `for`(rarity: Rarity, morph: Morph?) -> Foil {
        switch morph {
        case .shadow: return Foil(colors: [Color(hex: 0x6B5A9A), Color(hex: 0x2A2240), Color(hex: 0xB9A6FF), Color(hex: 0x3B2F5C)],
                                  accent: Color(hex: 0xB9A6FF), glow: Color(hex: 0x7B5CFF))
        case .cloud: return Foil(colors: [.white, Color(hex: 0xC9D6F0), Color(hex: 0xFFF4FA), Color(hex: 0xAFC0E0)],
                                 accent: Color(hex: 0xDDE6F8), glow: .white)
        case .starlit: return gold
        case nil: break
        }
        switch rarity {
        case .common: return Foil(colors: [Color(hex: 0xE3A673), Color(hex: 0x8A5532), Color(hex: 0xF5C9A0), Color(hex: 0x9C6238)],
                                  accent: Color(hex: 0xE8B48A), glow: .black)
        case .uncommon: return Foil(colors: [Color(hex: 0xF2F4F8), Color(hex: 0x8D96A8), Color(hex: 0xFFFFFF), Color(hex: 0x9AA3B5)],
                                    accent: Color(hex: 0xD4DAE6), glow: Color(hex: 0x9AA3B5))
        case .rare: return gold
        case .superRare: return Foil(colors: [Color(hex: 0xFFC9B8), Color(hex: 0xB76E79), Color(hex: 0xFFE3D6), Color(hex: 0xC0807A)],
                                     accent: Color(hex: 0xFFC9B8), glow: Color(hex: 0xFF9E8A))
        case .mythic: return Foil(colors: [Color(hex: 0xFFE6A3), Color(hex: 0xFF9ED2), Color(hex: 0x9EC5FF), Color(hex: 0xA6FFE0)],
                                  accent: Color(hex: 0xFFE6A3), glow: Color(hex: 0xC99AFF))
        }
    }

    static let gold = Foil(colors: [Color(hex: 0xFFE6A3), Color(hex: 0x9B6D24), Color(hex: 0xFFF4CF), Color(hex: 0xB5832F)],
                           accent: Theme.Palette.gold, glow: Theme.Palette.gold)
}

/// A slow diagonal shine that drifts across the card, like a holographic trading card.
/// A bright glint gliding around the card's foil border, like light catching a real foil edge.
struct FoilGlint: View {
    let shape: RoundedRectangle
    var body: some View {
        TimelineView(Ambient.smooth()) { t in
            let turn = (t.date.timeIntervalSinceReferenceDate / 7).truncatingRemainder(dividingBy: 1)
            let glint = AngularGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.40),
                        .init(color: Color(hex: 0xFFF1C9).opacity(0.95), location: 0.5),
                        .init(color: .clear, location: 0.60), .init(color: .clear, location: 1)],
                center: .center, angle: .degrees(turn * 360))
            ZStack {
                shape.strokeBorder(glint, lineWidth: 3)
                shape.strokeBorder(glint, lineWidth: 8).blur(radius: 6).opacity(0.6)
            }
            .blendMode(.plusLighter)
        }
    }
}

/// A soft radial pool of light behind the animal, in the card's foil colour.
struct CardSpotlight: View {
    var color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [color.opacity(0.32), color.opacity(0.1), .clear], center: .init(x: 0.5, y: 0.6),
                               startRadius: 0, endRadius: geo.size.width * 0.5)
                // The ground the animal stands on: a faint lit ellipse.
                Ellipse().fill(RadialGradient(colors: [Color.white.opacity(0.16), .clear], center: .center,
                                              startRadius: 0, endRadius: geo.size.width * 0.3))
                    .frame(width: geo.size.width * 0.66, height: 34)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.86)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A gold hairline with a small star in the middle.
struct OrnamentRule: View {
    var color: Color = Theme.Palette.gold
    var body: some View {
        HStack(spacing: 10) {
            LinearGradient(colors: [.clear, color], startPoint: .leading, endPoint: .trailing).frame(height: 1)
            Twinkle().fill(color).frame(width: 11, height: 11)
            LinearGradient(colors: [color, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1)
        }
        .frame(maxWidth: 260)
        .accessibilityHidden(true)
    }
}

/// Rainbow light that slides across a holographic card as the phone tips. Almost nothing when held
/// still (no fake glare sweeping by itself); it wakes up when you move.
struct HoloSheen: View {
    var tilt: CGSize
    var strength: Double

    var body: some View {
        let shift: CGFloat = tilt.width * 0.55 + tilt.height * 0.35
        let amount = Double(min(1, sqrt(tilt.width * tilt.width + tilt.height * tilt.height)))
        LinearGradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: Color(hex: 0xFF9ED2).opacity(0.5), location: 0.3),
            .init(color: Color(hex: 0xFFE6A3).opacity(0.65), location: 0.42),
            .init(color: Color(hex: 0xA6FFE0).opacity(0.5), location: 0.54),
            .init(color: Color(hex: 0x9EC5FF).opacity(0.5), location: 0.66),
            .init(color: .clear, location: 1.0),
        ], startPoint: UnitPoint(x: -0.6 + shift, y: -0.3 + shift), endPoint: UnitPoint(x: 0.7 + shift, y: 1.1 + shift))
        .blendMode(.plusLighter)
        .opacity(strength * (0.03 + 0.5 * amount))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The world behind the animal on its card, drawn live:
/// - Shadow: a dark sun ringed in violet, smoke drifting along the ground, embers rising.
/// - Cloud: a pearl morning, a soft halo, clouds sliding by and glints falling like down.
/// - Starlit Eclipse: an eclipse with a gold corona in deep space, three depths of stars and the odd shooting star.
/// - Everyone else: slow gold dust over the night sky art.
/// Layers slide against each other as the phone tips (`tilt`), so the card has depth.
struct CardScene: View {
    let morph: Morph?
    let starSeed: UInt64?
    var animated = true
    var tilt: CGSize = .zero
    var glow: Color = Theme.Palette.gold

    var body: some View {
        if animated {
            TimelineView(Ambient.smooth()) { t in
                canvas(time: t.date.timeIntervalSinceReferenceDate)
            }
        } else {
            canvas(time: 0)
        }
    }

    private func canvas(time: Double) -> some View {
        Canvas { ctx, size in
            switch morph {
            case .shadow: drawShadow(ctx, size, time)
            case .cloud: drawCloud(ctx, size, time)
            case .starlit: drawStarlit(ctx, size, time)
            case nil: drawDust(ctx, size, time)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Helpers

    private func fillSky(_ ctx: GraphicsContext, _ size: CGSize, _ colors: [Color]) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: size.width / 2, y: 0),
                                       endPoint: CGPoint(x: size.width / 2, y: size.height)))
    }

    private func disc(_ c: CGPoint, _ r: Double) -> Path {
        let x = Double(c.x), y = Double(c.y)
        return Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func oval(_ c: CGPoint, _ rx: Double, _ ry: Double) -> Path {
        let x = Double(c.x), y = Double(c.y)
        return Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    /// A layer's sideways slide for the current tilt; deeper layers pass a smaller `depth`.
    private func slide(_ depth: Double) -> (x: Double, y: Double) {
        (x: -Double(tilt.width) * depth, y: -Double(tilt.height) * depth * 0.7)
    }

    // MARK: Everyone else

    private func drawDust(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        var rng = SeededRNG(seed: 0xD0571)
        let s = slide(10)
        for _ in 0..<18 {
            let x0 = Double.random(in: 0...1, using: &rng)
            let y0 = Double.random(in: 0...1, using: &rng)
            let speed = Double.random(in: 0.015...0.04, using: &rng)
            let r = Double.random(in: 0.8...1.9, using: &rng)
            let phase = Double.random(in: 0...6.28, using: &rng)
            let y = Ease.loop(y0 - time * speed)
            let x = x0 + sin(time * 0.4 + phase) * 0.02
            let a = (0.25 + 0.45 * (0.5 + 0.5 * sin(time * 1.5 + phase))) * Ease.pulse(y)
            ctx.fill(disc(CGPoint(x: x * Double(size.width) + s.x, y: y * Double(size.height) + s.y), r), with: .color(glow.opacity(a)))
        }
    }

    // MARK: Shadow

    private func drawShadow(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        fillSky(ctx, size, [Color(hex: 0x09060F), Color(hex: 0x1B1230), Color(hex: 0x3A2A5E)])
        // The dark sun.
        let s = slide(8)
        let sun = CGPoint(x: w * 0.5 + s.x, y: h * 0.46 + s.y)
        let r = w * 0.31
        let breath = 0.85 + 0.15 * sin(time * 0.9)
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 18))
            l.stroke(disc(sun, r), with: .color(Color(hex: 0x7B5CFF).opacity(0.75 * breath)), lineWidth: 20)
        }
        ctx.fill(disc(sun, r), with: .color(Color(hex: 0x07050D).opacity(0.82)))
        ctx.stroke(disc(sun, r), with: .color(Color(hex: 0xD9CCFF).opacity(0.85)), lineWidth: 1.6)
        ctx.stroke(disc(sun, r + 7), with: .color(Color(hex: 0xB9A6FF).opacity(0.25)), lineWidth: 0.8)
        // Smoke sliding along the ground.
        let near = slide(16)
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 22))
            var rng = SeededRNG(seed: 0x5A0CE)
            for i in 0..<6 {
                let y0 = Double.random(in: 0.72...0.98, using: &rng)
                let speed = Double.random(in: 0.012...0.03, using: &rng) * (i % 2 == 0 ? 1 : -1)
                let phase = Double.random(in: 0...1, using: &rng)
                let wide = Double.random(in: 0.28...0.5, using: &rng)
                let x = Ease.loop(phase + time * speed) * 1.6 - 0.3
                let c = CGPoint(x: x * w + near.x, y: y0 * h + near.y + sin(time * 0.5 + Double(i)) * 5)
                l.fill(oval(c, wide * w, h * 0.07), with: .color(Color(hex: 0x9B86E8).opacity(0.2)))
            }
        }
        // Embers.
        var rng = SeededRNG(seed: 0xE3BE2)
        for i in 0..<22 {
            let x0 = Double.random(in: 0...1, using: &rng)
            let y0 = Double.random(in: 0...1, using: &rng)
            let speed = Double.random(in: 0.03...0.09, using: &rng)
            let rr = Double.random(in: 0.9...2.2, using: &rng)
            let phase = Double.random(in: 0...6.28, using: &rng)
            let y = Ease.loop(y0 - time * speed)
            let x = x0 + sin(time * 0.8 + phase) * 0.03
            let a = (0.35 + 0.65 * (0.5 + 0.5 * sin(time * 3 + phase))) * Ease.pulse(y)
            let p = CGPoint(x: x * w + near.x, y: y * h + near.y)
            ctx.fill(disc(p, rr * 2.4), with: .color(Color(hex: 0x7B5CFF).opacity(a * 0.25)))
            ctx.fill(disc(p, rr), with: .color(Color(hex: i % 4 == 0 ? 0xFF9EE0 : 0xD9CCFF).opacity(a)))
        }
    }

    // MARK: Cloud

    private func drawCloud(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        fillSky(ctx, size, [Color(hex: 0x8FB4F2), Color(hex: 0xCFE2FF), Color(hex: 0xFFE8F1)])
        // A halo with a pearl ring.
        let s = slide(8)
        let sun = CGPoint(x: w * 0.5 + s.x, y: h * 0.46 + s.y)
        ctx.fill(disc(sun, w * 0.5), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0.35), Color.white.opacity(0)]),
                                                            center: sun, startRadius: 0, endRadius: w * 0.5))
        let pearls: [(UInt32, Double)] = [(0xFFB8DA, 0.3), (0xFFF1B8, 0.315), (0xB8F2DE, 0.33), (0xB8D0FF, 0.345)]
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 2.5))
            for ring in pearls {
                l.stroke(disc(sun, w * ring.1), with: .color(Color(hex: ring.0).opacity(0.7)), lineWidth: 3.2)
            }
        }
        // Clouds sliding by, far ones slower.
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 9))
            var rng = SeededRNG(seed: 0xC10D5)
            for i in 0..<7 {
                let y0 = Double.random(in: 0.08...0.95, using: &rng)
                let speed = Double.random(in: 0.006...0.02, using: &rng)
                let phase = Double.random(in: 0...1, using: &rng)
                let scale = Double.random(in: 0.6...1.2, using: &rng)
                let depth = 6 + Double(i) * 3
                let d = slide(depth)
                let x = Ease.loop(phase + time * speed) * 1.7 - 0.35
                let c = CGPoint(x: x * w + d.x, y: y0 * h + d.y)
                let rw = w * 0.16 * scale, rh = h * 0.045 * scale
                l.fill(oval(c, rw, rh), with: .color(Color.white.opacity(0.9)))
                let cx = x * w + d.x, cy = y0 * h + d.y
                l.fill(oval(CGPoint(x: cx - rw * 0.45, y: cy - rh * 0.7), rw * 0.5, rh * 0.9), with: .color(Color.white.opacity(0.9)))
                l.fill(oval(CGPoint(x: cx + rw * 0.3, y: cy - rh * 0.9), rw * 0.42, rh * 1.0), with: .color(Color.white.opacity(0.9)))
            }
        }
        // Glints drifting down like down feathers.
        var rng = SeededRNG(seed: 0xF3A7)
        let near = slide(18)
        for _ in 0..<16 {
            let x0 = Double.random(in: 0...1, using: &rng)
            let y0 = Double.random(in: 0...1, using: &rng)
            let speed = Double.random(in: 0.02...0.05, using: &rng)
            let rr = Double.random(in: 2.5...6, using: &rng)
            let phase = Double.random(in: 0...6.28, using: &rng)
            let y = Ease.loop(y0 + time * speed)
            let x = x0 + sin(time * 0.7 + phase) * 0.04
            let wink = 0.5 + 0.5 * sin(time * 2.2 + phase)
            let p = CGPoint(x: x * w + near.x, y: y * h + near.y)
            ctx.fill(Twinkle.path(center: p, radius: rr * (0.5 + 0.5 * wink)), with: .color(Color.white.opacity(0.95 * Ease.pulse(y))))
        }
    }

    // MARK: Starlit Eclipse

    private func drawStarlit(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        fillSky(ctx, size, [Color(hex: 0x04051A), Color(hex: 0x12143C), Color(hex: 0x2B2468)])
        // Nebula.
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 42))
            let far = slide(5)
            l.fill(oval(CGPoint(x: w * 0.2 + far.x, y: h * 0.3 + far.y), w * 0.3, h * 0.2), with: .color(Color(hex: 0xB45CFF).opacity(0.3)))
            l.fill(oval(CGPoint(x: w * 0.85 + far.x, y: h * 0.62 + far.y), w * 0.3, h * 0.22), with: .color(Color(hex: 0x2FC7C0).opacity(0.2)))
            l.fill(oval(CGPoint(x: w * 0.6 + far.x, y: h * 0.12 + far.y), w * 0.28, h * 0.14), with: .color(Color(hex: 0x3D6BFF).opacity(0.28)))
        }
        // Three depths of stars.
        var rng = SeededRandom(seed: (starSeed ?? 7) ^ 0x5eed)
        let layers: [(Int, Double, Double, Double)] = [(64, 4, 0.5, 1.2), (30, 10, 0.9, 1.9), (9, 18, 2.6, 4.6)]
        for (index, layer) in layers.enumerated() {
            let d = slide(layer.1)
            for _ in 0..<layer.0 {
                let x = Double.random(in: -0.05...1.05, using: &rng) * w + d.x
                let y = Double.random(in: -0.05...1.05, using: &rng) * h + d.y
                let r = Double.random(in: layer.2...layer.3, using: &rng)
                let phase = Double.random(in: 0...6.28, using: &rng)
                let a = 0.4 + 0.6 * (0.5 + 0.5 * sin(time * (1.1 + Double(index) * 0.5) + phase))
                let p = CGPoint(x: x, y: y)
                if index == 2 {
                    ctx.fill(disc(p, r * 1.6), with: .color(Theme.Palette.gold.opacity(0.18 * a)))
                    ctx.fill(Twinkle.path(center: p, radius: r * (0.7 + 0.3 * a)), with: .color(Theme.Palette.starlight.opacity(a)))
                } else {
                    ctx.fill(disc(p, r), with: .color(Theme.Palette.starlight.opacity(a * (index == 0 ? 0.7 : 1))))
                }
            }
        }
        // The eclipse: a black moon wearing a gold corona.
        let s = slide(8)
        let moon = CGPoint(x: w * 0.5 + s.x, y: h * 0.44 + s.y)
        let r = w * 0.29
        let breath = 0.85 + 0.15 * sin(time * 0.8)
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 26))
            l.stroke(disc(moon, r + 4), with: .color(Theme.Palette.gold.opacity(0.55 * breath)), lineWidth: 34)
        }
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 7))
            l.stroke(disc(moon, r), with: .color(Color(hex: 0xFFF1C9).opacity(0.95)), lineWidth: 7)
        }
        ctx.fill(disc(moon, r), with: .color(Color(hex: 0x05061A)))
        ctx.stroke(disc(moon, r), with: .color(Color(hex: 0xFFF6DA)), lineWidth: 1.4)
        // The "diamond ring": one bead of sunlight on the rim.
        let bead = CGPoint(x: Double(moon.x) + cos(-0.85) * r, y: Double(moon.y) + sin(-0.85) * r)
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 8))
            l.fill(disc(bead, 13), with: .color(Color.white.opacity(0.9)))
        }
        ctx.fill(Twinkle.path(center: bead, radius: 15 + 3 * sin(time * 2), pinch: 0.12), with: .color(.white))
        // Now and then, a shooting star.
        let u = Ease.loop(time / 7.5)
        if animated, u < 0.11 {
            let v = u / 0.11
            let head = CGPoint(x: w * (0.95 - 0.7 * v), y: h * (0.06 + 0.3 * v))
            let tail = CGPoint(x: w * (0.95 - 0.7 * v) + w * 0.16, y: h * (0.06 + 0.3 * v) - h * 0.07)
            var streak = Path()
            streak.move(to: tail)
            streak.addLine(to: head)
            ctx.stroke(streak, with: .linearGradient(Gradient(colors: [Color.white.opacity(0), Color.white.opacity(Ease.pulse(v))]),
                                                     startPoint: tail, endPoint: head),
                       style: StrokeStyle(lineWidth: 2, lineCap: .round))
            ctx.fill(disc(head, 2.2), with: .color(Color.white.opacity(Ease.pulse(v))))
        }
    }
}

/// Sky in flat colour bands (the art style has no gradients): equal bands, top to bottom.
struct FlatBands: View {
    let colors: [Color]
    var body: some View {
        VStack(spacing: 0) { ForEach(colors.indices, id: \.self) { colors[$0] } }
    }
}

/// A shareable picture of the card.
struct CardSnapshot: Transferable {
    let kin: Wanderkin
    let balance: GameBalance
    var wanderer: String? = nil

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { snapshot in
            try await MainActor.run {
                let renderer = ImageRenderer(content:
                    WanderkinCard(kin: snapshot.kin, balance: snapshot.balance, animated: false, wanderer: snapshot.wanderer)
                        .frame(width: 360).padding(20)
                        .background(Color(hex: 0x0B0D24)))
                renderer.scale = 3
                guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
        }
    }
}

/// Temperament, quirk, bond hearts and the likes found so far (living den). Likes not yet found stay hidden.
struct PersonalityLine: View {
    let kin: Wanderkin
    let personality: Personality
    let accent: Color

    private var likes: [String] {
        let p = personality
        var out: [String] = []
        if p.knows(.sweetSpot) { out.append(p.sweetSpot.title) }
        if p.knows(.treat) { out.append(p.favoriteTreat.rawValue) }
        if p.knows(.toy) { out.append(p.favoriteToy == .featherWand ? "feather wand" : p.favoriteToy.rawValue) }
        if p.knows(.decor) { out.append(GameStore.decorCatalog.item(p.favoriteDecor)?.name.lowercased() ?? p.favoriteDecor) }
        return out
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { n in
                    Image(systemName: n < kin.hearts ? "heart.fill" : "heart")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(n < kin.hearts ? Color(hex: 0xFF5E8A) : accent.opacity(0.35))
                }
            }
            .accessibilityLabel("Bond: \(kin.hearts) of 10 hearts")
            Text("\(personality.temperament.title) · \(personality.quirk.title)".uppercased())
                .font(.custom(Theme.atlasFont, size: 10)).tracking(1.8)
                .foregroundStyle(Theme.Palette.starlight)
                .multilineTextAlignment(.center)
            Text(likes.isEmpty ? "Likes: still a mystery" : "Loves " + likes.joined(separator: " · "))
                .font(.nunito(.caption, .bold)).foregroundStyle(Theme.Palette.mist)
                .multilineTextAlignment(.center)
        }
    }
}
