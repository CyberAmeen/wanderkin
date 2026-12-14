import SwiftUI

// "Sky Island": the Home hero (ChatGPT concept c3, art/ui-redesign/wk_ui_home_c3_skyisland.png).
// Your own floating island drifts in the sky. Your buddy sits at its edge, eggs rest in a nest on
// the big branch with lanterns showing steps left, a ring of pawprints orbits the island and lights
// up as you walk toward today's goal, today's steps fly on a banner and your wallet rides a balloon.

/// An illustrated icon cut from the ChatGPT icon sheet (Resources/UIIcons/icon_<name>.png).
struct UIIcon: View {
    let name: String
    var size: CGFloat = 32

    var body: some View {
        if let img = Self.image(name) {
            Image(uiImage: img).resizable().scaledToFit().frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }

    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: "icon_\(name)", withExtension: "png", subdirectory: "UIIcons"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[name] = img
        return img
    }
}

/// A wooden sign plank with a chunky number, pointed on one side like a trail marker.
struct WoodSign: View {
    @Environment(\.theme) private var theme
    let text: String
    var pointsRight = true
    var size: CGFloat = 17

    var body: some View {
        let shape = SignShape(pointsRight: pointsRight)
        Text(text)
            .font(theme.number(size))
            .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : Theme.Palette.ink)
            .lineLimit(1).fixedSize()
            .padding(.leading, pointsRight ? 10 : 18)
            .padding(.trailing, pointsRight ? 18 : 10)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    shape.fill(theme.isAtlas ? Color(hex: 0x2A2D62) : Color(hex: 0xE7B877))
                    // Wood grain: two faint lines.
                    shape.fill(.clear).overlay {
                        VStack(spacing: 7) {
                            Capsule().fill(Color.black.opacity(0.07)).frame(height: 1.5)
                            Capsule().fill(Color.black.opacity(0.07)).frame(height: 1.5)
                        }
                        .padding(.horizontal, 12)
                    }
                    shape.stroke(theme.isAtlas ? theme.line : Theme.Palette.ink, lineWidth: theme.isAtlas ? 1.2 : 2.5)
                }
                .background(shape.fill(theme.isAtlas ? Color.clear : Theme.Palette.ink).offset(y: 3))
            }
    }
}

struct SignShape: Shape {
    var pointsRight = true
    func path(in r: CGRect) -> Path {
        let tip: CGFloat = min(12, r.height / 2)
        var p = Path()
        if pointsRight {
            p.move(to: CGPoint(x: r.minX + 6, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - tip, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX - tip, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + 6, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX + 6, y: r.minY), control: CGPoint(x: r.minX - 2, y: r.midY))
        } else {
            p.move(to: CGPoint(x: r.maxX - 6, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + tip, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.minX + tip, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX - 6, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX - 6, y: r.minY), control: CGPoint(x: r.maxX + 2, y: r.midY))
        }
        p.closeSubpath()
        return p
    }
}

/// A puffy cloud made of overlapping circles: all outlines first, then all fills, so only the outer edge shows.
struct CloudBubble<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 26).padding(.vertical, 16)
            .background {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    let puffs: [(CGFloat, CGFloat, CGFloat)] = [
                        (0.18, 0.58, 0.34), (0.36, 0.34, 0.44), (0.6, 0.3, 0.48), (0.82, 0.52, 0.36),
                        (0.5, 0.66, 0.42), (0.28, 0.74, 0.3), (0.72, 0.76, 0.3),
                    ]
                    let fill = theme.isAtlas ? Color(hex: 0x1E2150) : Color(hex: 0xFFF8EA)
                    let edge = theme.isAtlas ? theme.line : Theme.Palette.ink
                    ZStack {
                        if !theme.isAtlas {
                            ForEach(puffs.indices, id: \.self) { i in
                                let pf = puffs[i]
                                Circle().fill(edge).frame(width: pf.2 * h * 2.2, height: pf.2 * h * 2.2)
                                    .position(x: pf.0 * w, y: pf.1 * h + 4)
                            }
                        }
                        ForEach(puffs.indices, id: \.self) { i in
                            let pf = puffs[i]
                            Circle().stroke(edge, lineWidth: theme.isAtlas ? 2 : 5)
                                .frame(width: pf.2 * h * 2.2, height: pf.2 * h * 2.2).position(x: pf.0 * w, y: pf.1 * h)
                        }
                        ForEach(puffs.indices, id: \.self) { i in
                            let pf = puffs[i]
                            Circle().fill(fill).frame(width: pf.2 * h * 2.2, height: pf.2 * h * 2.2).position(x: pf.0 * w, y: pf.1 * h)
                        }
                    }
                }
            }
    }
}


/// Art from Resources/SkyIsland, cached.
enum SkyArt {
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "SkyIsland"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[name] = img
        return img
    }
}

/// The sky behind the island: a painted sunset by day, a starry one at night.
struct SkyBackdrop: View {
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geo in
            if let img = SkyArt.image(theme.isAtlas ? "sky_night" : "sky_day") {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()
            } else {
                LinearGradient(colors: theme.isAtlas ? [Color(hex: 0x0B0D24), Color(hex: 0x2B2A6B)]
                                                     : [Color(hex: 0x8C7AD8), Color(hex: 0xF4A9B8), Color(hex: 0xFFD3A1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

struct SkyIslandHome: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(GameStore.self) private var store
    /// Display-only daily goal: one full orbit of pawprints (not a game rule).
    var dailyGoal = 10_000
    var onOpenBuddy: (Wanderkin) -> Void = { _ in }
    @State private var bob = false
    /// Drives the wave travelling along the steps pennant.
    @State private var flutter: CGFloat = 0
    @State private var claimed: Int?
    /// The step count as drawn (it rolls up to the real number).
    @State private var shownSteps = 0

    /// Island art size in pixels (Resources/SkyIsland/island.png).
    private let artAspect: CGFloat = 1283.0 / 1068.0
    private let prints = 26

    private var progress: CGFloat { CGFloat(min(1, Double(store.stepsToday) / Double(max(1, dailyGoal)))) }

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width * 0.94, 540)
            let h = w * artAspect
            let origin = CGPoint(x: (geo.size.width - w) / 2, y: max(170, geo.size.height - h - 46))
            let frame = CGRect(origin: origin, size: CGSize(width: w, height: h))
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in drawOrbit(ctx, frame, front: false) }
                island(frame)
                // The painting comes alive: lights flicker, the waterfall runs, petals or fireflies drift.
                IslandLife(night: theme.isAtlas, still: reduceMotion)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                Canvas { ctx, _ in drawOrbit(ctx, frame, front: true) }
                giftOnOrbit(frame)
                buddy(frame)
                nest(frame)
            }
            .offset(y: bob ? -5 : 5)
        }
        .overlay(alignment: .topLeading) { banner.padding(.leading, 14).padding(.top, 58) }
        .overlay(alignment: .topTrailing) { balloon.padding(.trailing, 14).padding(.top, 56) }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) { bob = true }
            withAnimation(.linear(duration: 2.6).repeatForever(autoreverses: false)) { flutter = 2 * .pi }
        }
        .accessibilityElement(children: .contain)
    }

    private func at(_ f: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: f.minX + x * f.width, y: f.minY + y * f.height)
    }

    // MARK: Island

    @ViewBuilder private func island(_ f: CGRect) -> some View {
        if let img = SkyArt.image("island") {
            Image(uiImage: img).resizable()
                .frame(width: f.width, height: f.height)
                // Night: cool the daytime painting; the lights keep a little warmth.
                .colorMultiply(theme.isAtlas ? Color(red: 0.6, green: 0.62, blue: 0.92) : .white)
                .position(x: f.midX, y: f.midY)
                .accessibilityHidden(true)
        }
    }

    // MARK: Pawprint orbit (today's steps toward the goal)

    private func orbitPoint(_ f: CGRect, _ theta: CGFloat) -> CGPoint {
        let c = at(f, 0.5, 0.73)
        return CGPoint(x: c.x + f.width * 0.49 * cos(theta), y: c.y + f.width * 0.13 * sin(theta))
    }

    /// Prints start at the front of the island and travel left, round the back, and home again.
    private func theta(_ fraction: CGFloat) -> CGFloat { .pi / 2 + fraction * 2 * .pi }

    private func drawOrbit(_ ctx: GraphicsContext, _ f: CGRect, front: Bool) {
        let night = theme.isAtlas
        let paw = ctx.resolve(Image(systemName: "pawprint.fill"))
        let lit = progress
        let gold = night ? Theme.Palette.gold : Color(hex: 0xFFC93C)
        // The faint track, then the lit part of it.
        for pass in 0..<2 {
            var track = Path()
            let steps = 120
            var started = false
            for i in 0...steps {
                let fr = CGFloat(i) / CGFloat(steps)
                let th = theta(fr)
                let isFront = sin(th) > 0
                let include = isFront == front && (pass == 0 || fr <= lit)
                let p = orbitPoint(f, th)
                if include {
                    if started { track.addLine(to: p) } else { track.move(to: p); started = true }
                } else {
                    started = false
                }
            }
            if pass == 0 {
                ctx.stroke(track, with: .color(.white.opacity(front ? 0.35 : 0.2)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            } else {
                ctx.drawLayer { l in
                    l.addFilter(.blur(radius: 6))
                    l.stroke(track, with: .color(gold.opacity(0.9)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                }
                ctx.stroke(track, with: .color(Color(hex: 0xFFF1B8)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            }
        }
        for k in 0..<prints {
            let fr = CGFloat(k) / CGFloat(prints)
            let th = theta(fr)
            guard (sin(th) > 0) == front else { continue }
            let p = orbitPoint(f, th)
            let depth = 0.78 + 0.22 * sin(th)
            let size = f.width * 0.055 * depth
            let isLit = fr < lit
            var c = ctx
            c.translateBy(x: p.x, y: p.y)
            // Point the toes along the direction of travel.
            let dx = -sin(th), dy = cos(th) * 0.23
            c.rotate(by: .radians(atan2(dy, dx) + .pi / 2))
            if isLit {
                c.drawLayer { l in
                    l.addFilter(.blur(radius: size * 0.35))
                    l.fill(Path(ellipseIn: CGRect(x: -size * 0.7, y: -size * 0.7, width: size * 1.4, height: size * 1.4)),
                           with: .color(gold.opacity(0.85)))
                }
            }
            var pr = paw
            pr.shading = .color(isLit ? Color(hex: 0xFFF6D6) : .white.opacity(front ? 0.45 : 0.28))
            c.draw(pr, in: CGRect(x: -size / 2, y: -size / 2, width: size, height: size))
        }
    }

    /// The Daily Trail gift waits on the orbit at its step goal; tap to open when it's reached.
    @ViewBuilder private func giftOnOrbit(_ f: CGRect) -> some View {
        if store.state.hasPickedStarter {
            let goal = store.engine.balance.dailyTrail.goal
            let status = store.dailyTrailStatus
            let ready: Bool = { if case .ready = status { return true } else { return false } }()
            let done: Bool = { if case .claimed = status { return true } else { return false } }()
            let p = orbitPoint(f, theta(CGFloat(min(1, Double(goal) / Double(max(1, dailyGoal))))))
            Button {
                guard ready else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.spring) { claimed = store.claimDailyTrail() }
            } label: {
                VStack(spacing: 0) {
                    UIIcon(name: "gift", size: f.width * 0.11)
                        .opacity(done ? 0.6 : 1)
                        .modifier(NeonPulse(color: Theme.Palette.gold, active: ready))
                        .overlay(alignment: .topTrailing) {
                            if done {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 16, weight: .black))
                                    .foregroundStyle(.white, Color(hex: 0x4CC46A))
                            }
                        }
                    if ready || claimed != nil {
                        WoodSign(text: claimed.map { "+\($0.formatted())" } ?? "Open!", size: 14)
                    }
                }
            }
            .buttonStyle(.plain)
            .position(x: min(max(p.x, 46), f.maxX + f.minX - 46), y: p.y - f.width * 0.05)
            .accessibilityLabel(ready ? "Daily Trail gift is ready. Open it."
                                : done ? "Daily Trail gift opened today" : "Daily Trail gift at \(goal.formatted()) steps")
        }
    }

    // MARK: Nest and egg lanterns

    @ViewBuilder private func nest(_ f: CGRect) -> some View {
        let eggs = Array(store.state.eggs.prefix(3))
        if !eggs.isEmpty {
            let base = at(f, 0.16, 0.385)
            let eggW = f.width * 0.12
            ZStack {
                // Lanterns hang above each egg with its steps left.
                HStack(alignment: .bottom, spacing: eggW * 0.25) {
                    ForEach(eggs) { egg in
                        VStack(spacing: 2) {
                            Lantern(text: egg.stepsLeft.formatted(), glow: egg.progress >= 0.75, width: max(44, eggW * 0.95))
                            Rectangle().fill(Theme.Palette.ink.opacity(0.6)).frame(width: 1.5, height: eggW * 0.25)
                            EggView(kind: egg.kind, progress: egg.progress, wobble: egg.progress >= 0.75 && !reduceMotion)
                                .frame(width: eggW, height: eggW * 1.25)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Egg, \(egg.stepsLeft.formatted()) steps to hatch")
                    }
                }
                .offset(y: -eggW * 1.05)
                NestShape()
                    .fill(Color(hex: 0xB07A3E))
                    .overlay(NestShape().stroke(Theme.Palette.ink, lineWidth: 2.2))
                    .overlay(alignment: .center) {
                        // Woven twigs.
                        VStack(spacing: 3) {
                            Capsule().fill(Color(hex: 0x8A5A2B)).frame(height: 2)
                            Capsule().fill(Color(hex: 0x8A5A2B)).frame(height: 2)
                        }
                        .padding(.horizontal, 10)
                    }
                    .frame(width: CGFloat(eggs.count) * eggW * 1.25 + eggW * 0.4, height: eggW * 0.6)
                    .offset(y: eggW * 0.25)
                    .colorMultiply(theme.isAtlas ? Color(red: 0.6, green: 0.62, blue: 0.92) : .white)
            }
            .position(base)
        }
    }

    // MARK: Buddy

    @ViewBuilder private func buddy(_ f: CGRect) -> some View {
        if let kin = store.state.buddy {
            let feet = at(f, 0.28, 0.64)
            let h = f.width * 0.46
            // CreatureScene puts the feet groundShare below the view's middle.
            Button { onOpenBuddy(kin) } label: {
                CreatureView(kin: kin, animation: .idle, strolls: false, widthShare: 0.9, groundShare: 0.38)
                    .id(kin.id)
                    .frame(width: h * 1.2, height: h)
            }
            .buttonStyle(.plain)
            .position(x: feet.x, y: feet.y - h * 0.38)
            .background {
                // Walking-buddy mark (matches the den and kin grids): a glowing gold ring on the grass.
                BuddyGroundRing(pulse: !reduceMotion)
                    .frame(width: h * 0.8, height: h * 0.2)
                    .position(x: feet.x, y: feet.y)
            }
            .overlay {
                // And a gold "Walking" pill above its head.
                HStack(spacing: 4) {
                    Image(systemName: "figure.walk").font(.system(size: 11, weight: .black))
                    Text("Walking").font(.nunito(.caption2, .black))
                }
                .foregroundStyle(Theme.Palette.ink)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE38A), Theme.Palette.gold], startPoint: .top, endPoint: .bottom)))
                .overlay(Capsule().stroke(Theme.Palette.ink, lineWidth: 2))
                .shadow(color: Theme.Palette.gold.opacity(0.8), radius: 6)
                // Beside the ears, clear of the egg lanterns on the branch.
                .position(x: feet.x + h * 0.5, y: feet.y - h * 0.84)
                .accessibilityHidden(true)
            }
            .accessibilityLabel("Open \(kin.name ?? CreatureLibrary.displayName(for: kin.species))'s card, your walking buddy")
        }
    }

    // MARK: Banner (today's steps)

    private var banner: some View {
        let shape = Pennant(phase: flutter)
        return VStack(alignment: .center, spacing: -4) {
            Text(shownSteps.formatted())
                .font(theme.number(42))
                .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : Theme.Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(shownSteps)))
            Text("of \(dailyGoal.formatted()) steps").font(.nunito(.caption, .black)).foregroundStyle(theme.muted)
            if let problem = store.stepProblem {
                Text(problem).font(.nunito(.caption2, .bold)).foregroundStyle(Color(hex: 0xD2453A))
                    .multilineTextAlignment(.center).frame(maxWidth: 170).padding(.top, 4)
            }
        }
        .padding(.leading, 34).padding(.trailing, 38).padding(.vertical, 12)
        .background {
            ZStack {
                if !theme.isAtlas { shape.fill(Theme.Palette.ink).offset(y: 4) }
                shape.fill(theme.isAtlas ? Color(hex: 0x1E2150) : Color(hex: 0xFFF1CF))
                shape.stroke(theme.isAtlas ? theme.line : Theme.Palette.ink, lineWidth: theme.isAtlas ? 1.5 : 3)
            }
        }
        // The pole the banner flies from.
        .overlay(alignment: .leading) {
            Capsule().fill(Color(hex: 0x8A5A2B))
                .overlay(Capsule().stroke(Theme.Palette.ink, lineWidth: 2))
                .frame(width: 8)
                .padding(.vertical, -14)
                .offset(x: 10)
        }
        .rotationEffect(.degrees(-4))
        // The count rolls up when Home opens and whenever new steps come in.
        .onAppear { withAnimation(.easeOut(duration: reduceMotion ? 0 : 0.9)) { shownSteps = store.stepsToday } }
        .onChange(of: store.stepsToday) { _, steps in withAnimation(.spring(response: 0.5)) { shownSteps = steps } }
        .accessibilityElement(children: .combine)
    }

    // MARK: Balloon (wallet)

    private var balloon: some View {
        let ink = Theme.Palette.ink
        return VStack(spacing: 0) {
            ZStack {
                Ellipse().fill(Color(hex: 0xFF8A4C))
                // Cream stripes.
                HStack(spacing: 9) {
                    ForEach(0..<3, id: \.self) { _ in Capsule().fill(Color(hex: 0xFFF1CF)).frame(width: 9) }
                }
                .clipShape(Ellipse())
                UIIcon(name: "paw", size: 26)
                Ellipse().stroke(ink, lineWidth: 2.5)
            }
            .frame(width: 70, height: 66)
            // Ropes.
            HStack(spacing: 22) {
                Rectangle().fill(ink).frame(width: 1.5, height: 14).rotationEffect(.degrees(12))
                Rectangle().fill(ink).frame(width: 1.5, height: 14).rotationEffect(.degrees(-12))
            }
            HStack(spacing: 3) {
                UIIcon(name: "steps", size: 18)
                Text((store.state.wallet ?? 0).formatted()).font(theme.number(15)).foregroundStyle(ink).monospacedDigit()
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0xE7B877))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(ink, lineWidth: 2.5))
                    .background(RoundedRectangle(cornerRadius: 9).fill(ink).offset(y: 3))
            }
        }
        .colorMultiply(theme.isAtlas ? Color(red: 0.75, green: 0.75, blue: 0.95) : .white)
        // It drifts and leans a little, like a balloon on a breeze.
        .rotationEffect(.degrees(bob ? 2.5 : -2.5), anchor: .bottom)
        .offset(y: bob ? 4 : -4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((store.state.wallet ?? 0).formatted()) steps to spend")
    }
}

/// A banner with a wavy flying edge, attached on the left. `phase` moves a wave along it (it flutters).
struct Pennant: Shape {
    var phase: CGFloat = 0
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    func path(in r: CGRect) -> Path {
        // The cloth is pinned at the pole, so the wave grows toward the free end.
        let near = sin(phase) * 3
        let far = sin(phase - 1.7) * 5
        let tip = sin(phase - 2.6) * 4
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + 4))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + tip),
                   control1: CGPoint(x: r.minX + r.width * 0.35, y: r.minY - 8 + near),
                   control2: CGPoint(x: r.minX + r.width * 0.65, y: r.minY + 10 + far))
        p.addLine(to: CGPoint(x: r.maxX - 16, y: r.midY + tip))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY + tip))
        p.addCurve(to: CGPoint(x: r.minX, y: r.maxY - 2),
                   control1: CGPoint(x: r.minX + r.width * 0.65, y: r.maxY + 10 + far),
                   control2: CGPoint(x: r.minX + r.width * 0.35, y: r.maxY - 8 + near))
        p.closeSubpath()
        return p
    }
}

/// Life laid over the island painting (same frame as island.png, positions are shares of it): the string
/// lights, window and door lantern flicker warmly, the waterfall runs and throws mist, the pond glints,
/// and petals drift down by day while fireflies wander at night. Light only adds (it never covers the art).
struct IslandLife: View {
    var night: Bool
    var still: Bool

    /// String-light bulbs on the painting.
    private static let bulbs: [(Double, Double)] = [
        (0.155, 0.248), (0.211, 0.249), (0.257, 0.238), (0.325, 0.212), (0.370, 0.189), (0.491, 0.212),
        (0.550, 0.238), (0.620, 0.246), (0.685, 0.232), (0.770, 0.261), (0.818, 0.282),
    ]

    var body: some View {
        TimelineView(Ambient.slow(paused: still)) { t in
            let time = t.date.timeIntervalSinceReferenceDate
            ZStack {
                Canvas { ctx, size in drawLights(ctx, size, time) }
                    .blendMode(.plusLighter)
                Canvas { ctx, size in
                    drawWater(ctx, size, time)
                    if night { drawFireflies(ctx, size, time) } else { drawPetals(ctx, size, time) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func glow(_ ctx: GraphicsContext, _ c: CGPoint, _ r: Double, _ color: Color, _ a: Double) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(Gradient(colors: [color.opacity(a), color.opacity(a * 0.35), color.opacity(0)]),
                                       center: c, startRadius: 0, endRadius: r))
    }

    private func drawLights(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        let power = night ? 1.0 : 0.45
        let warm = Color(hex: 0xFFC15A)
        for (i, b) in Self.bulbs.enumerated() {
            // Each bulb breathes at its own pace, with the odd quick flicker.
            let slow = 0.5 + 0.5 * sin(time * (0.9 + Double(i % 4) * 0.23) + Double(i) * 1.9)
            let quick = 0.5 + 0.5 * sin(time * 7.3 + Double(i) * 4.1)
            let a = (0.55 + 0.35 * slow + 0.1 * quick) * power
            glow(ctx, CGPoint(x: b.0 * w, y: b.1 * h), w * (night ? 0.062 : 0.045), warm, a)
        }
        // The round window: a slow hearth glow.
        let hearth = 0.8 + 0.2 * sin(time * 1.3) * sin(time * 0.37)
        glow(ctx, CGPoint(x: 0.695 * w, y: 0.343 * h), w * (night ? 0.16 : 0.1), Color(hex: 0xFFB13D), 0.75 * hearth * power)
        // The door lantern: a candle.
        let candle = 0.72 + 0.18 * sin(time * 9.1) * sin(time * 2.3) + 0.1 * sin(time * 15.7)
        glow(ctx, CGPoint(x: 0.414 * w, y: 0.39 * h), w * (night ? 0.12 : 0.07), Color(hex: 0xFFA63A), 0.85 * candle * power)
        if night {
            // Warm light pooling on the doorstep, and moonlight on the pond.
            glow(ctx, CGPoint(x: 0.54 * w, y: 0.47 * h), w * 0.2, Color(hex: 0xFF9A3D), 0.22 * hearth)
            glow(ctx, CGPoint(x: 0.8 * w, y: 0.565 * h), w * 0.12, Color(hex: 0x9EC5FF), 0.3)
        }
    }

    private func drawWater(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        let left = 0.708 * w, right = 0.796 * w, top = 0.66 * h, bottom = 0.94 * h
        var rng = SeededRNG(seed: 0xFA115)
        // Streaks of white water sliding down the fall.
        for _ in 0..<11 {
            let x = left + Double.random(in: 0.08...0.92, using: &rng) * (right - left)
            let speed = Double.random(in: 0.55...0.95, using: &rng)
            let phase = Double.random(in: 0...1, using: &rng)
            let len = Double.random(in: 0.012...0.03, using: &rng) * h
            let u = Ease.loop(time * speed + phase)
            let y = top + u * u * (bottom - top)
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addLine(to: CGPoint(x: x, y: min(bottom, y + len)))
            ctx.stroke(streak, with: .color(Color.white.opacity(0.45 * Ease.pulse(u))), style: StrokeStyle(lineWidth: w * 0.006, lineCap: .round))
        }
        // Mist puffing out where it falls away into the sky.
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: w * 0.012))
            var rng2 = SeededRNG(seed: 0x3157)
            for _ in 0..<6 {
                let phase = Double.random(in: 0...1, using: &rng2)
                let drift = Double.random(in: -0.05...0.05, using: &rng2)
                let u = Ease.loop(time * 0.45 + phase)
                let c = CGPoint(x: (left + right) / 2 + drift * w * u * 2, y: bottom - 0.01 * h + u * 0.03 * h)
                let r = w * (0.02 + 0.035 * u)
                l.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.7, width: r * 2, height: r * 1.4)),
                       with: .color(Color.white.opacity((night ? 0.35 : 0.6) * Ease.pulse(u))))
            }
        }
        // Glints on the pond.
        let glints: [(Double, Double, Double)] = [(0.74, 0.585, 0), (0.86, 0.6, 2.1), (0.8, 0.548, 4.2), (0.9, 0.57, 1.2)]
        for g in glints {
            let wink = max(0, sin(time * 1.6 + g.2))
            ctx.fill(Twinkle.path(center: CGPoint(x: g.0 * w, y: g.1 * h), radius: w * 0.016 * wink),
                     with: .color(Color.white.opacity(0.9 * wink)))
        }
    }

    private func drawPetals(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        var rng = SeededRNG(seed: 0x9E7A1)
        for i in 0..<7 {
            let x0 = Double.random(in: 0.1...0.9, using: &rng)
            let speed = Double.random(in: 0.035...0.06, using: &rng)
            let phase = Double.random(in: 0...1, using: &rng)
            let sway = Double.random(in: 0.03...0.07, using: &rng)
            let u = Ease.loop(time * speed + phase)
            // They let go of the canopy and spiral down past the island.
            let x = (x0 + sin(u * 9 + Double(i)) * sway + u * 0.08) * w
            let y = (0.12 + u * 0.72) * h
            var g = ctx
            g.translateBy(x: x, y: y)
            g.rotate(by: .radians(u * 14 + Double(i)))
            g.scaleBy(x: 1, y: 0.35 + 0.65 * abs(cos(u * 11 + Double(i))))
            g.opacity = Ease.pulse(u) * 0.95
            let r = w * 0.011
            let petal = Path(ellipseIn: CGRect(x: -r, y: -r * 0.62, width: r * 2, height: r * 1.24))
            g.fill(petal, with: .color(Color(hex: i % 3 == 0 ? 0xFFB7CF : 0xFFF6EC)))
            g.stroke(petal, with: .color(Theme.Palette.ink.opacity(0.35)), lineWidth: 0.8)
        }
    }

    private func drawFireflies(_ ctx: GraphicsContext, _ size: CGSize, _ time: Double) {
        let w = Double(size.width), h = Double(size.height)
        var rng = SeededRNG(seed: 0xF1EF)
        for i in 0..<12 {
            let cx = Double.random(in: 0.08...0.92, using: &rng)
            let cy = Double.random(in: 0.3...0.72, using: &rng)
            let a = Double.random(in: 0.2...0.5, using: &rng)
            let b = Double.random(in: 0.15...0.4, using: &rng)
            let phase = Double.random(in: 0...6.28, using: &rng)
            let x = (cx + sin(time * a + phase) * 0.06 + sin(time * a * 2.7 + phase) * 0.015) * w
            let y = (cy + cos(time * b + phase * 1.3) * 0.05) * h
            // Fireflies blink: mostly dark, then a slow pulse of light.
            let blink = pow(max(0, sin(time * 0.9 + phase + Double(i))), 3)
            let c = CGPoint(x: x, y: y)
            glow(ctx, c, w * 0.03, Color(hex: 0xE9FF8A), 0.7 * blink)
            ctx.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(Color(hex: 0xFBFFD6).opacity(blink)))
        }
    }
}

/// A woven nest bowl.
struct NestShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.2))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.2), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.15))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.2), control: CGPoint(x: r.midX, y: r.maxY + r.height * 0.6))
        p.closeSubpath()
        return p
    }
}

/// A paper lantern with a number, glowing warm when its egg is nearly ready.
struct Lantern: View {
    @Environment(\.theme) private var theme
    let text: String
    var glow = false
    var width: CGFloat = 44

    var body: some View {
        let ink = Theme.Palette.ink
        VStack(spacing: 0) {
            Capsule().fill(Color(hex: 0x6B4A2B)).frame(width: width * 0.5, height: 5)
            Text(text)
                .font(theme.number(max(10, width * 0.26)))
                .foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, 4)
                .frame(width: width, height: width * 0.78)
                .background {
                    RoundedRectangle(cornerRadius: width * 0.28)
                        .fill(LinearGradient(colors: [Color(hex: 0xFFE7A3), Color(hex: 0xFFC25C)], startPoint: .top, endPoint: .bottom))
                }
                .overlay(RoundedRectangle(cornerRadius: width * 0.28).stroke(ink, lineWidth: 2))
                .shadow(color: Color(hex: 0xFFB938).opacity(glow ? 0.95 : 0.45), radius: glow ? 12 : 6)
            Capsule().fill(Color(hex: 0x6B4A2B)).frame(width: width * 0.4, height: 4)
        }
        .modifier(NeonPulse(color: Color(hex: 0xFFB938), active: glow))
    }
}

/// A pulsing gold ring on the ground under the walking buddy.
struct BuddyGroundRing: View {
    var pulse = true
    @State private var on = false

    var body: some View {
        ZStack {
            Ellipse().fill(Theme.Palette.gold.opacity(0.35)).blur(radius: 8)
            Ellipse().stroke(Theme.Palette.gold, lineWidth: 3)
            Ellipse().stroke(Color(hex: 0xFFF1B8), lineWidth: 1.2).padding(3)
        }
        .scaleEffect(on ? 1.08 : 0.94)
        .opacity(on ? 1 : 0.7)
        .onAppear {
            guard pulse else { on = true; return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { on = true }
        }
        .accessibilityHidden(true)
    }
}
