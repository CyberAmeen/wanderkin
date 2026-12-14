import SwiftUI
import UIKit

// The app's own chrome for the "Storybook Deluxe" look: the tab bar, the wordmark, screen titles,
// labels, the step ring and the den picture behind Home. Everything reads the current Theme,
// so the Night Atlas skin comes for free.

// MARK: Tabs

enum AppTab: String, CaseIterable, Identifiable {
    case home, trips, den, book
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .trips: "Trips"
        case .den: "Den"
        case .book: "Book"
        }
    }

    /// Each tab's own candy colour (selected tile, by day).
    var candy: Color {
        switch self {
        case .home: Color(hex: 0xFFC93C)
        case .trips: Color(hex: 0x5BD16E)
        case .den: Color(hex: 0xFF7EB6)
        case .book: Color(hex: 0x8F7CFF)
        }
    }

    /// Illustrated icon (Resources/UIIcons).
    var icon: String {
        switch self {
        case .home: "home"
        case .trips: "map"
        case .den: "den"
        case .book: "book"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .trips: "map.fill"
        case .den: "leaf.fill"
        case .book: "book.fill"
        }
    }
}

/// The custom tab bar. Bottom pill on a normal phone; a side rail on the leading edge when the
/// space is wide (iPhone Duo inner display), so it never sits under the reserved status-bar area.
/// The tab bar: four tiny floating islets with illustrated icons (Sky Island concept).
/// The chosen islet glows in its tab's candy colour and lifts. Becomes a side rail on wide screens.
struct WKTabBar: View {
    @Environment(\.theme) private var theme
    @Binding var selection: AppTab
    var vertical = false
    var badges: [AppTab: Int] = [:]

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 26)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(AppTab.allCases) { tab in item(tab) }
        }
        .padding(.horizontal, vertical ? 6 : 12)
        .padding(.top, vertical ? 12 : 6)
        .padding(.bottom, vertical ? 28 : 18) // room for the rocks hanging under the islets
        .background {
            // A soft fade so the islets read over whatever scrolls behind them.
            if !vertical {
                // Over the den the scene itself runs to the bottom edge, so only a light shade sits under the islets.
                let base: Color = selection == .den ? Color(hex: 0x0B1026) : theme.page
                let strength: Double = selection == .den ? (theme.isAtlas ? 0.5 : 0.28) : 1
                LinearGradient(stops: [.init(color: base.opacity(0), location: 0),
                                       .init(color: base.opacity(0.9 * strength), location: 0.32),
                                       .init(color: base.opacity(strength), location: 0.58)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -34).padding(.horizontal, -40)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
        }
    }

    private func item(_ tab: AppTab) -> some View {
        let on = tab == selection
        let stone = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            if !on {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { selection = tab }
            }
        } label: {
            VStack(spacing: 0) {
                UIIcon(name: tab.icon, size: on ? 40 : 34)
                    .saturation(on ? 1 : 0.7)
                    .shadow(color: on && theme.isAtlas ? theme.accent.opacity(0.8) : .clear, radius: 8)
                Text(theme.isAtlas ? tab.title.uppercased() : tab.title)
                    .font(theme.isAtlas ? .custom(Theme.atlasFont, size: 9) : .nunito(.caption2, .black))
                    .tracking(theme.isAtlas ? 1.4 : 0.2)
                    .foregroundStyle(theme.isAtlas ? (on ? theme.accent : theme.muted) : Theme.Palette.ink.opacity(on ? 1 : 0.75))
            }
            .frame(width: 72, height: 54)
            .background(alignment: .top) {
                // A tiny floating islet: grassy top, rocky underside.
                let night = theme.isAtlas
                let ink = night ? theme.line.opacity(on ? 1 : 0.55) : Theme.Palette.ink
                let lw: CGFloat = night ? 1.2 : 2.5
                ZStack(alignment: .top) {
                    if on {
                        Ellipse().fill(tab.candy.opacity(night ? 0.6 : 0.75)).blur(radius: 14)
                            .frame(width: 96, height: 80).offset(y: -6)
                    }
                    IsletRock()
                        .fill(night ? Color(hex: 0x3A3566) : Color(hex: 0xB0703F))
                        .overlay(IsletRock().stroke(ink, lineWidth: lw))
                        .frame(width: 64, height: 26)
                        .offset(y: 50)
                    if !night { stone.fill(ink).frame(height: 54).offset(y: 3) }
                    stone.fill(night ? Color(hex: 0x2F5A5C) : (on ? Color(hex: 0xA6E05C) : Color(hex: 0x86C24F)))
                        .frame(height: 54)
                    Capsule().fill(.white.opacity(night ? 0.12 : 0.35)).frame(height: 5).padding(.horizontal, 14)
                        .padding(.top, 5)
                    stone.strokeBorder(ink, lineWidth: lw).frame(height: 54)
                }
                .frame(width: 72)
            }
            .offset(y: on ? -5 : 0)
            .overlay(alignment: .topTrailing) {
                if let n = badges[tab], n > 0 {
                    Text("\(n)").font(.nunito(.caption2, .black)).foregroundStyle(.white)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Circle().fill(Color(hex: 0xD2453A)))
                        .overlay(Circle().strokeBorder(theme.isAtlas ? .clear : theme.line, lineWidth: 2))
                        .offset(x: 4, y: -8)
                }
            }
            .frame(maxWidth: vertical ? nil : .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityValue(badges[tab].map { $0 > 0 ? "\($0) waiting" : "" } ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The rocky underside of a tab islet: a jagged point hanging below the grass.
struct IsletRock: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.12, y: r.minY + r.height * 0.45))
        p.addLine(to: CGPoint(x: r.midX + r.width * 0.14, y: r.minY + r.height * 0.6))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX - r.width * 0.16, y: r.minY + r.height * 0.62))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.1, y: r.minY + r.height * 0.42))
        p.closeSubpath()
        return p
    }
}

// MARK: Type pieces

/// Text with a thick coloured outline and a solid drop, like the outlines on the creature art.
/// Used for the wordmark and big celebratory titles.
struct OutlinedText: View {
    let text: String
    var font: Font
    var fill: Color = Theme.Palette.starlight
    var outline: Color = Theme.Palette.ink
    var width: CGFloat = 2.5
    var drop: CGFloat = 3

    var body: some View {
        let base = Text(text).font(font)
        ZStack {
            // A ring of offset copies makes a smooth outline (SwiftUI has no text stroke).
            ForEach(0..<16, id: \.self) { i in
                let a = Double(i) / 16 * 2 * .pi
                base.foregroundStyle(outline).offset(x: cos(a) * width, y: sin(a) * width + drop)
                base.foregroundStyle(outline).offset(x: cos(a) * width, y: sin(a) * width)
            }
            base.foregroundStyle(fill)
        }
        .padding(width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// The "Wanderkin" wordmark.
struct Wordmark: View {
    @Environment(\.theme) private var theme
    /// Roughly the old cap height; the painted logo is drawn about 1.5x taller than this.
    var size: CGFloat = 34
    var body: some View {
        if let logo = SkyArt.image("wordmark") {
            // Amin's pick (Dec 14): friendly rounded orange letters, paw toes on the W, dotted trail ending in a pawprint
            // (ChatGPT, keyed from green screen: art/logos). Same art by day and night.
            Image(uiImage: logo).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(height: size * 1.55)
                .shadow(color: .black.opacity(theme.isAtlas ? 0.45 : 0.18), radius: 4, y: 2)
                .accessibilityLabel("Wanderkin")
        } else if theme.isAtlas {
            Text("WANDERKIN").font(.custom(Theme.atlasFont, size: size * 0.7)).tracking(size * 0.16)
                .foregroundStyle(Color(hex: 0xF6DFA0))
                .shadow(color: theme.accent.opacity(0.5), radius: 8)
        } else {
            OutlinedText(text: "Wanderkin", font: .custom(Theme.frauncesLogo, size: size),
                         fill: Theme.Palette.starlight, outline: theme.line, width: 2.2, drop: 3)
        }
    }
}

/// A small spaced-out label above a number or a section ("TODAY", "PARENTS").
struct SectionLabel: View {
    @Environment(\.theme) private var theme
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(theme.isAtlas ? .custom(Theme.atlasFont, size: 12, relativeTo: .caption) : .nunito(.caption, .black))
            .tracking(theme.isAtlas ? 2.6 : 1.3)
            .foregroundStyle(theme.isAtlas ? theme.accent.opacity(0.85) : theme.muted)
    }
}

/// The big title at the top of a tab's screen, replacing the system navigation title.
struct ScreenTitle<Trailing: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).heading(.largeTitle)
                if let subtitle {
                    Text(subtitle).font(.nunito(.subheadline, .bold)).foregroundStyle(theme.muted)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 6)
    }
}

extension ScreenTitle where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A round button with an ink outline (menus, close, info).
struct RoundIconButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.system(size: 17, weight: .heavy))
            .foregroundStyle(theme.isAtlas ? theme.accent : theme.text)
            .frame(width: 44, height: 44)
            .background {
                if theme.isAtlas {
                    Circle().fill(Theme.Palette.indigoDeep.opacity(0.6))
                    Circle().strokeBorder(theme.line, lineWidth: 1)
                } else {
                    Circle().fill(theme.line).offset(y: 3)
                    Circle().fill(theme.card).offset(y: pressed ? 3 : 0)
                    Circle().strokeBorder(theme.line, lineWidth: 2.5).offset(y: pressed ? 3 : 0)
                }
            }
            .offset(y: pressed && !theme.isAtlas ? 3 : 0)
            .scaleEffect(pressed && theme.isAtlas ? 0.92 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.55), value: pressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: pressed) { _, now in now }
    }
}

/// A rounded "sticker" chip: step wallet, rarity, small facts.
struct StickerChip: View {
    @Environment(\.theme) private var theme
    let text: String
    var systemImage: String? = nil
    var fill: Color? = nil
    var foreground: Color? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 13, weight: .heavy)) }
            Text(text).font(.nunito(.subheadline, .black)).monospacedDigit()
        }
        .foregroundStyle(foreground ?? (theme.isAtlas ? theme.accent : theme.text))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background {
            if theme.isAtlas {
                Capsule().fill(Theme.Palette.indigoDeep.opacity(0.6))
                Capsule().strokeBorder(theme.line.opacity(0.7), lineWidth: 1)
            } else {
                Capsule().fill(theme.line).offset(y: 3)
                Capsule().fill(fill ?? theme.card)
                Capsule().strokeBorder(theme.line, lineWidth: 2.5)
            }
        }
        .padding(.bottom, theme.isAtlas ? 0 : 3)
    }
}

// MARK: Step ring

/// Today's steps toward the daily goal, as a thick outlined ring.
struct StepRing: View {
    @Environment(\.theme) private var theme
    var value: Double
    var size: CGFloat = 96

    var body: some View {
        let v = max(0, min(1, value))
        ZStack {
            Circle().fill(theme.card)
            Circle().stroke(theme.tile, lineWidth: size * 0.13).padding(size * 0.11)
            Circle().trim(from: 0, to: v)
                .stroke(theme.accent, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(size * 0.11)
                .shadow(color: theme.isAtlas ? theme.accent : .clear, radius: 5)
            if !theme.isAtlas {
                Circle().strokeBorder(theme.line, lineWidth: 2.5)
                Circle().strokeBorder(theme.line, lineWidth: 2.5).padding(size * 0.165 + size * 0.065 * 2)
            } else {
                Circle().strokeBorder(theme.line.opacity(0.6), lineWidth: 1)
            }
            Text("\(Int((v * 100).rounded()))%")
                .font(theme.number(size * 0.2, relativeTo: .headline))
                .foregroundStyle(theme.text)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((v * 100).rounded())) percent of today's goal")
    }
}

// MARK: Den backdrop

/// A window onto the den (the same layered art as the Den tab) for the current time of day:
/// sky, clouds and the hollow-tree glade, cropped so the meadow just in front of the door sits at
/// the bottom edge, where whatever stands on it (your buddy) belongs.
struct DenBackdrop: View {
    var time: TimeOfDay = DemoMode.timeOfDay(Date())
    /// Den canvas row (of 2340) that lands on the bottom edge.
    var groundRow: CGFloat = 1330
    var layers = ["sky", "clouds", "back"]

    var body: some View {
        GeometryReader { geo in
            // Show the middle ~1080 columns of the 2160-wide canvas, more if the view is wide.
            let s = max(geo.size.width / 1080, geo.size.height / groundRow)
            let w = 2160 * s, h = 2340 * s
            ZStack(alignment: .topLeading) {
                ForEach(layers, id: \.self) { layer in
                    if let img = Self.image(layer, time) {
                        Image(uiImage: img).resizable().frame(width: w, height: h)
                    }
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .offset(x: (geo.size.width - w) / 2, y: geo.size.height - groundRow * s)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private static var cache: [String: UIImage] = [:]

    static func image(_ layer: String, _ time: TimeOfDay) -> UIImage? {
        let name = "den_\(layer)_\(time.rawValue)"
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Den"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[name] = img
        return img
    }
}

// MARK: Sheet top

/// The cream "page" that slides over the den picture on Home: rounded top with an ink edge.
struct SheetTop: Shape {
    var radius: CGFloat = 30
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + radius),
             cornerRadii: RectangleCornerRadii(topLeading: radius, bottomLeading: 0, bottomTrailing: 0, topTrailing: radius),
             style: .continuous)
    }
}

// MARK: Nameplate and round icon

/// The name sign above your buddy on Home. Day: a tilted sunset sticker. Night: glowing gold capitals.
struct Nameplate: View {
    @Environment(\.theme) private var theme
    let text: String
    var detail: String? = nil
    var star = false

    var body: some View {
        if theme.isAtlas {
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    if star { Image(systemName: "star.fill").font(.system(size: 11)) }
                    Text(text.uppercased()).font(.custom(Theme.atlasHeavy, size: 22)).tracking(3)
                }
                .foregroundStyle(Theme.Palette.goldLight)
                .shadow(color: Theme.Palette.gold.opacity(0.6), radius: 10)
                if let detail {
                    Text(detail.uppercased()).font(.custom(Theme.atlasFont, size: 10)).tracking(2.4)
                        .foregroundStyle(Theme.Palette.mist)
                }
            }
        } else {
            HStack(spacing: 6) {
                if star { Image(systemName: "star.fill").font(.system(size: 13, weight: .black)).foregroundStyle(Theme.Palette.gold) }
                Text(text).font(.custom(Theme.frauncesBlack, size: 20))
                if let detail {
                    Text("· " + detail).font(.nunito(.footnote, .black)).opacity(0.9)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(Theme.Palette.starlight)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                shape.fill(theme.line).offset(y: 3)
                shape.fill(theme.accent)
                shape.strokeBorder(theme.line, lineWidth: 2.5)
            }
            .rotationEffect(.degrees(-2))
            .padding(.horizontal, 24)
        }
    }
}

/// The look of RoundIconButtonStyle, for labels that aren't Buttons (Menu labels).
struct RoundIcon: View {
    @Environment(\.theme) private var theme
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .heavy))
            .foregroundStyle(theme.isAtlas ? theme.accent : theme.text)
            .frame(width: 44, height: 44)
            .background {
                if theme.isAtlas {
                    Circle().fill(Theme.Palette.indigoDeep.opacity(0.6))
                    Circle().strokeBorder(theme.line, lineWidth: 1)
                } else {
                    Circle().fill(theme.line).offset(y: 3)
                    Circle().fill(theme.card)
                    Circle().strokeBorder(theme.line, lineWidth: 2.5)
                }
            }
    }
}

// MARK: Star field

/// A quiet field of fixed stars behind night screens (seeded, so it never jumps between screens).
struct StarField: View {
    var count = 90
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 0x57A2)
            for i in 0..<count {
                let x = Double.random(in: 0...1, using: &rng) * size.width
                let y = Double.random(in: 0...1, using: &rng) * size.height
                let r = Double.random(in: 0.5...1.6, using: &rng)
                let a = Double.random(in: 0.25...0.8, using: &rng)
                let gold = i % 9 == 0
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color((gold ? Theme.Palette.gold : Theme.Palette.starlight).opacity(a)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Celebration rays

/// Flat alternating rays that turn slowly (hatches and big moments). No gradients, like the art.
struct SunRays: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color
    var count = 18
    @State private var spin = false

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = max(size.width, size.height)
            for i in 0..<count {
                let a0 = Double(i) / Double(count) * 2 * .pi
                let a1 = a0 + .pi / Double(count)
                var p = Path()
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + cos(a0) * r, y: c.y + sin(a0) * r))
                p.addLine(to: CGPoint(x: c.x + cos(a1) * r, y: c.y + sin(a1) * r))
                p.closeSubpath()
                ctx.fill(p, with: .color(color.opacity(0.35)))
            }
        }
        .mask(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 40, endRadius: 420))
        .rotationEffect(.degrees(spin ? 360 : 0))
        .onAppear {
            guard !reduceMotion else { return }   // rays stay still with Reduce Motion
            withAnimation(.linear(duration: 60).repeatForever(autoreverses: false)) { spin = true }
        }
        .accessibilityHidden(true)
    }
}


// MARK: Rarity colours

extension Rarity {
    /// Bright, saturated rarity colours, the same everywhere (chips, book tiles, card badges).
    var color: Color {
        switch self {
        case .common: Color(hex: 0x8E9AAF)
        case .uncommon: Color(hex: 0x4CC46A)
        case .rare: Color(hex: 0x3DA5FF)
        case .superRare: Color(hex: 0xB45CFF)
        case .mythic: Color(hex: 0xFFB938)
        }
    }
}

/// A rarity badge: a candy pill with an ink outline by day, a glowing pill by night.
struct RarityChip: View {
    @Environment(\.theme) private var theme
    let rarity: Rarity
    var body: some View {
        Text(rarity.title.uppercased())
            .font(.nunito(.caption, .black)).tracking(1)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 0, y: 1)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background {
                Capsule().fill(rarity.color)
                Capsule().fill(.white.opacity(0.3)).frame(height: 4).padding(.horizontal, 6)
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, 3)
                Capsule().strokeBorder(theme.isAtlas ? rarity.color.opacity(0.9) : theme.line, lineWidth: theme.isAtlas ? 1 : 2)
            }
            .shadow(color: rarity >= .rare ? rarity.color.opacity(0.7) : .clear, radius: 8)
    }
}

/// A soft pulsing glow, for neon-feeling rare things (morph cards, mythics).
struct NeonPulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color
    var active = true
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .shadow(color: active ? color.opacity(on ? 0.85 : 0.35) : .clear, radius: on ? 22 : 12)
            .onAppear {
                guard active else { return }
                guard !reduceMotion else { on = true; return }   // a steady glow instead of a pulse
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { on = true }
            }
    }
}
