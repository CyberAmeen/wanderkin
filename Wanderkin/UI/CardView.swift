import SwiftUI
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

    var body: some View {
        NavigationStack {
            ScrollView {
                if let kin {
                    VStack(spacing: 18) {
                        WanderkinCard(kin: kin, balance: store.engine.balance, animated: true, stamps: store.state.stamps ?? [],
                                      wanderer: wandererLine)
                        HStack(spacing: 12) {
                            if store.awayKin.contains(kin.id) {
                                Label("Out exploring", systemImage: "map").foregroundStyle(theme.muted)
                            } else if store.state.buddyID != kin.id {
                                Button("Walk with \(kin.name ?? "this one")", systemImage: "figure.walk") {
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
                    .padding()
                }
            }
            .themedPage()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        // The show-off card always sits in the Starlit Luxe look, day or night.
        .environment(\.theme, .atlas)
        .preferredColorScheme(.dark)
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
                    } else {
                        CardBackground(morph: kin.morph, starSeed: kin.starSeed, animated: animated)
                    }
                }
                // A soft pool of light the animal stands in (a stage, not a sticker).
                CardSpotlight(color: foil.glow)
                if animated {
                    // Feet near the bottom and sized by height, so the animal fills the frame.
                    CreatureView(kin: kin, animation: .idle, widthShare: 1.0, groundShare: 0.36)
                        .shadow(color: Theme.Palette.gold.opacity(0.3), radius: 14)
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
                        Image(systemName: "sparkle").font(.system(size: 12, weight: .bold)).foregroundStyle(foil.accent)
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
        .background(Color(hex: 0x10122E))
        .clipShape(shape)
        .overlay {
            if rarity == .mythic && animated {
                // Mythic frames shift through the rainbow.
                TimelineView(.animation(minimumInterval: 1 / 30)) { t in
                    shape.strokeBorder(foil.gradient, lineWidth: 4)
                        .hueRotation(.degrees(t.date.timeIntervalSinceReferenceDate * 60))
                }
            } else {
                shape.strokeBorder(foil.gradient, lineWidth: 3)
            }
        }
        .overlay(shape.inset(by: 6).strokeBorder(foil.accent.opacity(0.35), lineWidth: 0.75))
        // A glint of light that travels slowly around the foil edge (replaces the old diagonal sweep).
        .overlay { if animated { FoilGlint(shape: shape).allowsHitTesting(false) } }
        // Morphs and mythics glow like neon; the rest get a soft foil glow.
        .modifier(NeonPulse(color: foil.glow, active: kin.morph != nil || rarity == .mythic))
        .shadow(color: foil.glow.opacity(0.35), radius: 16)
        .environment(\.theme, .atlas)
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

    var gradient: AngularGradient { AngularGradient(colors: colors + [colors[0]], center: .center) }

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
        TimelineView(.animation(minimumInterval: 1 / 30)) { t in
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
            Image(systemName: "sparkle").font(.system(size: 10, weight: .bold)).foregroundStyle(color)
            LinearGradient(colors: [color, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1)
        }
        .frame(maxWidth: 260)
        .accessibilityHidden(true)
    }
}

/// The picture area behind the animal: plain, dusky (Shadow), pearly (Cloud) or a night sky (Starlit).
struct CardBackground: View {
    let morph: Morph?
    let starSeed: UInt64?
    var animated = true

    var body: some View {
        switch morph {
        case .starlit:
            ZStack {
                FlatBands(colors: [Theme.Palette.indigoDeep, Color(hex: 0x171A44), Theme.Palette.indigo])
                if animated {
                    TimelineView(.animation) { t in sky(time: t.date.timeIntervalSinceReferenceDate) }
                } else {
                    sky(time: 0)
                }
            }
        case .shadow:
            FlatBands(colors: [Color(red: 0.1, green: 0.09, blue: 0.16), Color(red: 0.2, green: 0.17, blue: 0.29),
                               Color(red: 0.3, green: 0.26, blue: 0.42)])
        case .cloud:
            FlatBands(colors: [.white, Color(red: 0.93, green: 0.95, blue: 1.0), Color(red: 1.0, green: 0.94, blue: 0.97)])
        case nil:
            FlatBands(colors: [Color(hex: 0xFBEFD9), Color(hex: 0xF7DDBE), Theme.Palette.peach])
        }
    }

    private func sky(time: Double) -> some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: (starSeed ?? 7) ^ 0x5eed)
            for _ in 0..<70 {
                let x = Double.random(in: 0...1, using: &rng) * size.width
                let y = Double.random(in: 0...1, using: &rng) * size.height
                let r = Double.random(in: 0.6...2.0, using: &rng)
                let phase = Double.random(in: 0...6.28, using: &rng)
                let a = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 1.6 + phase))
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Theme.Palette.starlight.opacity(a)))
            }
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
