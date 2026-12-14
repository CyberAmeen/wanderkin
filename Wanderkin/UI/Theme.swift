import SwiftUI
import UIKit

/// The game's two looks (design doc, "Visual direction"): a warm picture book by day
/// ("Storybook Dusk") that becomes a star atlas at night ("Night Atlas"), following the real clock.
/// Body text is Nunito in both; only headings, colours and framing change.
/// Dec 2026 "Storybook Deluxe" pass: soft chunky Fraunces (SuperSoft, 72pt optical size) for titles
/// and big numbers, warm-brown secondary text, cream-white cards, and the den sky behind Home.
struct Theme: Equatable {
    enum Skin { case storybook, atlas }
    var skin: Skin

    static let storybook = Theme(skin: .storybook)
    static let atlas = Theme(skin: .atlas)

    /// Dawn, day and sunset are Storybook; night is the Atlas.
    static func at(_ date: Date) -> Theme { DemoMode.timeOfDay(date) == .night ? .atlas : .storybook }

    var isAtlas: Bool { skin == .atlas }

    // MARK: Palette

    enum Palette {
        static let cream = Color(hex: 0xF6EEDD)
        static let ink = Color(hex: 0x3B2A20)
        static let sunset = Color(hex: 0xFF6E3F)
        static let peach = Color(hex: 0xF2B28A)
        static let sage = Color(hex: 0x7E9A6B)
        static let indigoDeep = Color(hex: 0x0B0D24)
        static let indigo = Color(hex: 0x22265A)
        static let gold = Color(hex: 0xE9C46A)
        static let starlight = Color(hex: 0xFFF6DA)
        /// Pale gold for night titles and numbers.
        static let goldLight = Color(hex: 0xFFF1C9)
        static let mist = Color(hex: 0xB9B3C9)
    }

    /// Behind everything on a screen.
    var page: Color { isAtlas ? Palette.indigoDeep : Color(hex: 0xFFF4E0) }
    /// Card fill.
    var card: Color { isAtlas ? Color(hex: 0x1A1D4A) : Color(hex: 0xFFFDF7) }
    /// Top of the sky, shown when Home is pulled down past the den picture.
    var skyTop: Color { isAtlas ? Color(hex: 0x14163C) : Color(hex: 0xF2A27E) }
    /// Main text.
    var text: Color { isAtlas ? Palette.starlight : Palette.ink }
    /// Secondary text.
    var muted: Color { isAtlas ? Palette.mist : Color(hex: 0x86664F) }
    /// The one bold accent: sunset orange by day, gold by night.
    var accent: Color { isAtlas ? Palette.gold : Palette.sunset }
    /// Text drawn on top of the accent.
    var onAccent: Color { isAtlas ? Palette.indigoDeep : Palette.cream }
    /// Card outline: thick ink by day, a gold hairline by night.
    var line: Color { isAtlas ? Palette.gold.opacity(0.75) : Palette.ink }
    var lineWidth: CGFloat { isAtlas ? 1 : 2.5 }
    /// Growth and "good" bars.
    var good: Color { isAtlas ? Palette.gold : Palette.sage }
    /// A softly highlighted tile (selected, or your buddy).
    var highlight: Color { accent.opacity(isAtlas ? 0.18 : 0.16) }
    /// A plain tile inside a card.
    var tile: Color { isAtlas ? Palette.indigoDeep.opacity(0.55) : Color(hex: 0xF3E8D2) }

    // MARK: Type

    func heading(_ style: Font.TextStyle) -> Font {
        let size = Font.baseSize(style) * (isAtlas ? 1.0 : 1.08)
        let heavy: Bool = switch style { case .largeTitle, .title, .title2: true; default: false }
        if isAtlas { return .custom(heavy ? Theme.atlasHeavy : Theme.atlasFont, size: size * 0.92, relativeTo: style) }
        return .custom(heavy ? Theme.frauncesBlack : Theme.frauncesBold, size: size, relativeTo: style)
    }

    /// Big numbers (today's steps, counts): chunky and soft by day, carved by night.
    func number(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        isAtlas ? .custom(Theme.atlasHeavy, size: size * 0.95, relativeTo: style)
                : .custom(Theme.frauncesBlack, size: size, relativeTo: style)
    }

    /// PostScript names of the bundled fonts (Resources/Fonts, SIL Open Font License).
    static let frauncesBlack = "Fraunces72ptSuperSoft-Black"
    static let frauncesBold = "Fraunces72ptSuperSoft-Bold"
    /// Night ("Starlit Luxe") capitals.
    static let atlasFont = "Cinzel-Bold"
    static let atlasHeavy = "Cinzel-ExtraBold"
    /// Only for the Wanderkin wordmark: the "wonky" display cut.
    static let frauncesLogo = "Fraunces144ptSuperSoftWonky-Black"

    /// Night headings are carved capitals with wide spacing, like map labels.
    var headingTracking: CGFloat { isAtlas ? 1.6 : 0 }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension Font {
    enum NunitoWeight: String {
        case regular = "Nunito-Regular", bold = "Nunito-Bold", extraBold = "Nunito-ExtraBold", black = "Nunito-Black"
    }

    /// Nunito, sized like the matching system text style and scaling with Dynamic Type.
    static func nunito(_ style: TextStyle, _ weight: NunitoWeight = .regular) -> Font {
        .custom(weight.rawValue, size: baseSize(style), relativeTo: style)
    }

    static func baseSize(_ style: TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.storybook }

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

// MARK: Building blocks

/// A heading in the current look's display face.
struct HeadingText: ViewModifier {
    @Environment(\.theme) private var theme
    let style: Font.TextStyle
    func body(content: Content) -> some View {
        content.font(theme.heading(style)).tracking(theme.headingTracking)
            .textCase(theme.isAtlas ? .uppercase : nil)
            .foregroundStyle(theme.isAtlas ? AnyShapeStyle(Theme.Palette.goldLight) : AnyShapeStyle(HierarchicalShapeStyle.primary))
            .shadow(color: theme.isAtlas ? Theme.Palette.gold.opacity(0.35) : .clear, radius: 10)
    }
}

/// Day: a cream paper card with a thick ink outline and a solid drop edge.
/// Night: an indigo panel framed by a gold hairline, like a map legend.
struct PaperCard: ViewModifier {
    @Environment(\.theme) private var theme
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(theme.text)
            .background {
                ZStack {
                    if !theme.isAtlas { shape.fill(theme.line).offset(y: 4) }
                    shape.fill(theme.card)
                    // Light catches the top of the card and it warms toward the bottom, like real paper under a lamp.
                    shape.fill(LinearGradient(colors: theme.isAtlas ? [Color.white.opacity(0.07), .clear, Color.black.opacity(0.12)]
                                                                    : [Color.white.opacity(0.9), .clear, Color(hex: 0xF2D9B0).opacity(0.35)],
                                              startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(theme.line, lineWidth: theme.lineWidth)
                    if theme.isAtlas { shape.inset(by: 4).strokeBorder(theme.line.opacity(0.35), lineWidth: 0.5) }
                }
                .shadow(color: theme.isAtlas ? Theme.Palette.gold.opacity(0.12) : .clear, radius: 14)
            }
            .padding(.bottom, theme.isAtlas ? 0 : 4)
    }
}

/// The main button: by day a sunset slab that presses down onto its ink edge;
/// by night a gold-framed label in carved capitals.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule()
        let pressed = configuration.isPressed
        return configuration.label
            .font(theme.isAtlas ? .custom(Theme.atlasFont, size: compact ? 14 : 16, relativeTo: .headline)
                                : .nunito(compact ? .subheadline : .headline, .extraBold))
            .tracking(theme.isAtlas ? 1.4 : 0)
            .textCase(theme.isAtlas ? .uppercase : nil)
            .padding(.horizontal, compact ? 14 : 20).padding(.vertical, compact ? 7 : 11)
            .foregroundStyle(theme.isAtlas ? theme.accent : theme.onAccent)
            .background {
                if theme.isAtlas {
                    shape.fill(theme.accent.opacity(pressed ? 0.22 : 0.08))
                    shape.strokeBorder(theme.accent, lineWidth: 1)
                } else {
                    shape.fill(theme.accent)
                    // Candy bevel: a light band across the top of the slab.
                    shape.fill(.white.opacity(0.32)).frame(height: compact ? 7 : 9)
                        .padding(.horizontal, 12).padding(.top, 4)
                        .frame(maxHeight: .infinity, alignment: .top)
                    shape.strokeBorder(theme.line, lineWidth: 2.5)
                }
            }
            .scaleEffect(pressed ? 0.96 : 1)
            .offset(y: theme.isAtlas ? 0 : (pressed ? 4 : 0))
            .background { if !theme.isAtlas { shape.fill(theme.line).offset(y: 4) } }
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.spring(response: 0.22, dampingFraction: 0.45), value: pressed)
            // You feel the slab go down.
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: pressed) { _, now in now }
    }
}

/// A smaller, quieter button (outline only).
struct OutlineButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nunito(.subheadline, .bold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .foregroundStyle(theme.text)
            .background(Capsule().fill(configuration.isPressed ? theme.highlight : .clear))
            .overlay(Capsule().strokeBorder(theme.line.opacity(theme.isAtlas ? 0.8 : 0.7), lineWidth: theme.isAtlas ? 1 : 1.5))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: configuration.isPressed) { _, now in now }
    }
}

/// A progress bar drawn in the current look (flat fill, outlined track).
struct ThemedBar: View {
    @Environment(\.theme) private var theme
    var value: Double
    var color: Color? = nil
    var height: CGFloat = 12
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.tile)
                Capsule().fill(theme.isAtlas
                               ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xC99A3E), Color(hex: 0xFFE6A3)], startPoint: .leading, endPoint: .trailing))
                               : AnyShapeStyle(color ?? theme.accent))
                    .overlay(alignment: .top) {
                        // A thin light edge along the top, like the rim highlight on the creatures.
                        if !theme.isAtlas { Capsule().fill(.white.opacity(0.35)).frame(height: 3).padding(.horizontal, 4).padding(.top, 2) }
                    }
                    .frame(width: max(height, max(0, min(1, value)) * geo.size.width))
                    .opacity(value <= 0 ? 0 : 1)
                    .shadow(color: theme.isAtlas ? (color ?? theme.accent).opacity(0.8) : .clear, radius: 4)
                Capsule().strokeBorder(theme.line.opacity(theme.isAtlas ? 0.6 : 1), lineWidth: theme.isAtlas ? 0.75 : 2)
            }
        }
        .frame(height: height)
    }
}

extension View {
    func heading(_ style: Font.TextStyle) -> some View { modifier(HeadingText(style: style)) }
    func paperCard(radius: CGFloat = 20) -> some View { modifier(PaperCard(radius: radius)) }
    /// The page colour behind a screen.
    func themedPage() -> some View { modifier(ThemedPage()) }
}

struct ThemedPage: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background {
                PageBackdrop().ignoresSafeArea()
            }
            .foregroundStyle(theme.text)
            .toolbarBackground(theme.page, for: .navigationBar)
            .toolbarColorScheme(theme.isAtlas ? .dark : .light, for: .navigationBar)
    }
}

/// What sits behind a whole screen. Day: warm paper, lit from the top, with a faint grain so it is not a
/// flat fill. Night: deep indigo with a glow low on the horizon and the fixed star field.
struct PageBackdrop: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.page
            if theme.isAtlas {
                LinearGradient(colors: [Color(hex: 0x1B1F58).opacity(0.9), .clear], startPoint: .top, endPoint: .center)
                RadialGradient(colors: [Color(hex: 0x4A3A9A).opacity(0.35), .clear], center: UnitPoint(x: 0.8, y: 1.05),
                               startRadius: 0, endRadius: 520)
                StarField()
            } else {
                LinearGradient(colors: [Color(hex: 0xFFF9EC), Color(hex: 0xFFF4E0), Color(hex: 0xFFEFD6)], startPoint: .top, endPoint: .bottom)
                PaperGrain()
            }
        }
        .accessibilityHidden(true)
    }
}

/// Paper grain: seeded specks and short fibres, barely there. Drawn once (it never animates).
struct PaperGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 0x9A9E2)
            let count = Int(size.width * size.height / 900)
            for i in 0..<count {
                let x = Double.random(in: 0...1, using: &rng) * size.width
                let y = Double.random(in: 0...1, using: &rng) * size.height
                let r = Double.random(in: 0.4...1.1, using: &rng)
                let dark = i % 3 != 0
                if i % 11 == 0 {
                    // A fibre.
                    let angle = Double.random(in: 0...3.14, using: &rng)
                    let len = Double.random(in: 4...10, using: &rng)
                    var fibre = Path()
                    fibre.move(to: CGPoint(x: x, y: y))
                    fibre.addLine(to: CGPoint(x: x + cos(angle) * len, y: y + sin(angle) * len))
                    ctx.stroke(fibre, with: .color(Color(hex: 0x8A5A2B).opacity(0.07)), lineWidth: 0.6)
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(dark ? Color(hex: 0x8A5A2B).opacity(0.07) : Color.white.opacity(0.5)))
                }
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// Keeps UIKit's navigation titles and tab bar in the current look.
enum ThemeChrome {
    static func apply(_ theme: Theme) {
        let titleFont = { (size: CGFloat) -> UIFont in
            UIFont(name: theme.isAtlas ? Theme.atlasFont : Theme.frauncesBlack, size: size) ?? .boldSystemFont(ofSize: size)
        }
        let text = UIColor(theme.text)
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(theme.page)
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.font: titleFont(18), .foregroundColor: text, .kern: theme.isAtlas ? 2 : 0]
        nav.largeTitleTextAttributes = [.font: titleFont(34), .foregroundColor: text, .kern: theme.isAtlas ? 2 : 0]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(theme.isAtlas ? Theme.Palette.indigoDeep : Theme.Palette.cream)
        tab.shadowColor = UIColor(theme.line.opacity(theme.isAtlas ? 0.5 : 1))
        let item = UITabBarItemAppearance()
        let tabFont = UIFont(name: "Nunito-Bold", size: 11) ?? .systemFont(ofSize: 11)
        item.normal.titleTextAttributes = [.font: tabFont, .foregroundColor: UIColor(theme.muted)]
        item.normal.iconColor = UIColor(theme.muted)
        item.selected.titleTextAttributes = [.font: tabFont, .foregroundColor: UIColor(theme.accent)]
        item.selected.iconColor = UIColor(theme.accent)
        tab.stackedLayoutAppearance = item
        tab.inlineLayoutAppearance = item
        tab.compactInlineLayoutAppearance = item
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }
}
