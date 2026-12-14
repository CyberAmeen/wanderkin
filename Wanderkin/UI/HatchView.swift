import SwiftUI
import UIKit

/// The hatch: the egg drops onto a lit stage, you tap it to crack it open (three taps, light leaking
/// from the cracks in its rarity colour), it draws light in while it charges, holds its breath, then
/// bursts: shell flies, a bloom of light, and the new Wanderkin steps out of the glow under a ribbon.
/// Rarer hatches build longer and celebrate harder (the room darkens, more light, rainbow for mythics
/// and Starlit). Then you name it.
struct HatchView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kin: Wanderkin
    let onDone: () -> Void

    private enum Phase: Equatable { case arriving, waiting, charging, revealed }
    @State private var phase: Phase = .arriving
    @State private var taps = 0
    @State private var kick: Double = 0
    @State private var squash: CGFloat = 1
    @State private var dropIn = false
    @State private var chargeStart = Date()
    @State private var tapAt: Date?
    @State private var burstAt: Date?
    @State private var inhale = false
    @State private var flash: Double = 0
    @State private var bloom: Double = 0
    @State private var showBanner = false
    @State private var showTitle = false
    @State private var showDetails = false
    @State private var name = ""
    @State private var rumble = HapticRumble()
    @FocusState private var nameFocused: Bool

    private var namedKin: Wanderkin {
        var k = kin
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { k.name = String(trimmed.prefix(20)) }
        return k
    }

    private var speciesName: String { CreatureLibrary.title(for: kin) }
    private var rarity: Rarity { CreatureLibrary.catalog.info(kin.species)?.rarity ?? .common }
    /// 0 (common) ... 4 (mythic); a morph counts one step rarer.
    private var tier: Int { min(4, Rarity.allCases.firstIndex(of: rarity)! + (kin.morph == nil ? 0 : 1)) }
    private var glow: Color {
        switch kin.morph {
        case .shadow?: Color(hex: 0x8F7CFF)
        case .cloud?: Color(hex: 0xCFE6FF)
        case .starlit?: Theme.Palette.gold
        case nil: rarity.color
        }
    }
    /// The light in the room after the reveal. A common's own colour is a quiet grey (kept for its ribbon),
    /// so its light stays the warm gold of the egg.
    private var light: Color { tier == 0 ? Color(hex: 0xFFC96B) : glow }
    /// Before the reveal the egg gives nothing away: its light is plain warm gold until the third tap.
    private var eggLight: Color { taps >= 3 ? light : Color(hex: 0xFFC96B) }
    private var rainbow: Bool { tier >= 4 || kin.morph == .starlit }
    private var chargeDuration: Double { 1.1 + 0.35 * Double(tier) }

    var body: some View {
        ZStack {
            HatchBackdrop(glow: light, dim: dimAmount, lit: phase == .revealed)
                .animation(.easeInOut(duration: 0.8), value: phase)
            rays
            VStack(spacing: 14) {
                Spacer(minLength: 16)
                stage.frame(height: 330)
                if phase == .revealed { details } else { prompt }
                Spacer()
            }
            if let burstAt {
                ConfettiBurst(start: burstAt, colors: confettiColors, count: 34 + tier * 20, originY: 0.36)
                    .ignoresSafeArea().allowsHitTesting(false)
            }
            // Reduce Motion also softens the white flash (no full-screen strobe).
            Color.white.opacity(reduceMotion ? flash * 0.3 : flash * 0.85).ignoresSafeArea().allowsHitTesting(false)
        }
        .task {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) { dropIn = true }
            try? await Task.sleep(for: .seconds(0.3))
            // The landing: a soft thud and a squash.
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.8)
            if !reduceMotion {
                withAnimation(.spring(response: 0.12, dampingFraction: 0.6)) { squash = 0.9 }
                try? await Task.sleep(for: .seconds(0.1))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.4)) { squash = 1 }
            }
            try? await Task.sleep(for: .seconds(0.3))
            phase = .waiting
            if DemoMode.hatchAuto {
                for _ in 0..<3 {
                    try? await Task.sleep(for: .seconds(0.45))
                    tapEgg()
                }
            }
        }
    }

    /// Rare hatches darken the room while they charge, so the burst lands harder.
    private var dimAmount: Double {
        phase == .charging && tier >= 2 ? 0.2 * Double(tier) : 0
    }

    // MARK: Pieces

    private var rays: some View {
        let lit = phase == .revealed
        return ZStack {
            SunRays(color: lit ? light : (theme.isAtlas ? Theme.Palette.gold : Theme.Palette.peach))
                .frame(width: 900, height: 900)
                .opacity(lit ? 0.8 : phase == .charging ? 0.0 : 0.22)
            if rainbow && lit {
                TimelineView(Ambient.smooth()) { t in
                    SunRays(color: .red, count: 24)
                        .frame(width: 900, height: 900)
                        .hueRotation(.degrees(t.date.timeIntervalSinceReferenceDate * 90))
                        .blendMode(.plusLighter).opacity(0.4)
                }
            }
        }
        .offset(y: -130)
        .animation(.easeInOut(duration: 0.6), value: phase)
        .allowsHitTesting(false)
    }

    private var stage: some View {
        ZStack {
            // The pool of light everything stands in.
            Ellipse()
                .fill(RadialGradient(colors: [glowOnStage.opacity(0.55), glowOnStage.opacity(0)], center: .center,
                                     startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 56)
                .offset(y: phase == .revealed ? 106 : 74)
                .opacity(phase == .revealed ? 1 : 0.35 + 0.2 * Double(taps))

            // The effects canvas is wider than a phone: it hangs off a 1-point anchor so it never widens the layout.
            Color.clear.frame(width: 1, height: 1).overlay {
                TimelineView(Ambient.action) { t in
                    HatchFX(time: t.date.timeIntervalSinceReferenceDate, color: phase == .revealed ? light : eggLight,
                            tier: tier, charge: inhale ? 0 : chargeProgress(t.date),
                            tapAge: tapAt.map { t.date.timeIntervalSince($0) },
                            burstAge: burstAt.map { t.date.timeIntervalSince($0) },
                            night: theme.isAtlas, still: reduceMotion)
                }
                .frame(width: 760, height: 760)
            }
            if phase != .revealed {
                // Where the egg touches the ground.
                Ellipse().fill(Color.black.opacity(theme.isAtlas ? 0.45 : 0.2))
                    .frame(width: 132 * (2 - squash), height: 20)
                    .blur(radius: 5)
                    .offset(y: 72)
                    .opacity(dropIn ? 1 : 0)
                TimelineView(Ambient.action) { t in
                    eggBody(now: t.date)
                }
                .offset(y: dropIn ? 0 : -560)
                .contentShape(Rectangle())
                .onTapGesture(perform: tapEgg)
                .accessibilityLabel("Egg. Tap to crack it open.")
                .accessibilityAddTraits(.isButton)
            } else {
                CreatureView(kin: kin, animation: .happy, widthShare: 0.8, groundShare: 0.32)
                    .frame(height: 330)
                    .transition(.scale(scale: 0.05, anchor: UnitPoint(x: 0.5, y: 0.8)).combined(with: .opacity))
                if let burstAt, !reduceMotion {
                    ShellPop(kind: kin.fromEgg, start: burstAt).frame(width: 230).allowsHitTesting(false)
                }
            }
            // The new Wanderkin steps out of a ball of light.
            Circle()
                .fill(RadialGradient(colors: [.white, .white.opacity(0.85), light.opacity(0.5), light.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 190))
                .frame(width: 380, height: 380)
                .scaleEffect(0.6 + 0.9 * (1 - bloom))
                .opacity(bloom)
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            if showBanner {
                RarityBanner(text: bannerText, color: glow, rainbow: rainbow, tier: tier)
                    .offset(y: -158)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
    }

    private var glowOnStage: Color { phase == .revealed ? light : eggLight }

    private func eggBody(now: Date) -> some View {
        let c = chargeProgress(now)
        let time = now.timeIntervalSinceReferenceDate
        // Idle: a hop-wiggle every couple of seconds asks to be tapped. Charging: shaking harder and faster,
        // then dead still for the breath before the burst. Reduce Motion: light only, no shaking.
        let idle: Double = phase == .waiting && !reduceMotion ? Self.idleWobble(time) : 0
        let shake: Double = phase == .charging && !reduceMotion && !inhale ? sin(time * (38 + 30 * c)) * (2 + 9 * c) : 0
        let swell: CGFloat = inhale ? 0.88 : (phase == .charging ? 1 + 0.07 * c : 1)
        let heat: Double = phase == .charging ? 0.6 + 0.4 * c : [0.0, 0.3, 0.5, 0.7][min(taps, 3)]
        let breathe: Double = 0.85 + 0.15 * sin(time * (phase == .charging ? 14 : 3))
        return ZStack {
            EggView(kind: kin.fromEgg, progress: crackProgress)
            EggCrackGlow(kind: kin.fromEgg, progress: crackProgress, color: eggLight, intensity: heat * breathe)
        }
        .frame(width: 230)
        .scaleEffect(x: 2 - squash, y: squash, anchor: UnitPoint(x: 0.5, y: 0.8))
        .scaleEffect(swell, anchor: UnitPoint(x: 0.5, y: 0.8))
        .rotationEffect(.degrees(kick + idle + shake), anchor: UnitPoint(x: 0.5, y: 0.8))
        .brightness(phase == .charging ? 0.18 * c : 0)
    }

    private var bannerText: String {
        switch kin.morph {
        case .shadow?: "SHADOW!"
        case .cloud?: "CLOUD!"
        case .starlit?: "STARLIT!"
        case nil: rarity.title.uppercased() + "!"
        }
    }

    /// Paper in the hatch's own colour family (plus gold and cream), not a party-store mix.
    private var confettiColors: [Color] {
        if rainbow { return Rarity.allCases.map(\.color) + [Theme.Palette.gold, Color(hex: 0xFFF6DA), Color(hex: 0xFF7EB6)] }
        return [light, glow, Theme.Palette.gold, Color(hex: 0xFFF6DA), Color(hex: 0xFFD9A0)]
    }

    private var crackProgress: Double { [0.0, 0.6, 0.8, 0.95][min(taps, 3)] }

    private var prompt: some View {
        VStack(spacing: 10) {
            Text(phase == .charging ? "Here it comes..." : taps == 0 ? "Tap the egg!" : ["", "Again!", "One more!", ""][min(taps, 3)])
                .heading(.title2)
                .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : theme.text)
                .contentTransition(.numericText())
                .animation(.spring, value: taps)
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    let on = i < taps
                    Twinkle(pinch: 0.3)
                        .fill(on ? eggLight : theme.muted.opacity(0.25))
                        .overlay(Twinkle(pinch: 0.3).stroke(theme.isAtlas ? Theme.Palette.gold.opacity(0.7) : Theme.Palette.ink,
                                                            style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)))
                        .frame(width: 18, height: 18)
                        .scaleEffect(on ? 1.25 : 1)
                        .shadow(color: on ? eggLight.opacity(0.9) : .clear, radius: 6)
                        .animation(.spring(response: 0.3, dampingFraction: 0.45), value: taps)
                }
            }
            .opacity(phase == .charging ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: phase)
        }
        .opacity(phase == .arriving ? 0 : 1)
        .animation(.easeOut(duration: 0.35), value: phase)
    }

    private var details: some View {
        VStack(spacing: 12) {
            Group {
                if theme.isAtlas {
                    Text("It's a \(speciesName)!").heading(.largeTitle).multilineTextAlignment(.center)
                } else {
                    OutlinedText(text: "It's a \(speciesName)!", font: .custom(Theme.frauncesLogo, size: 36),
                                 fill: Theme.Palette.starlight, outline: Theme.Palette.ink, width: 2.5, drop: 4)
                        .multilineTextAlignment(.center).padding(.horizontal)
                }
            }
            .scaleEffect(showTitle ? 1 : 0.7)
            .opacity(showTitle ? 1 : 0)
            if showDetails {
                if let parents = kin.parentSpecies, parents.count == 2 {
                    Text("\(CreatureLibrary.displayName(for: parents[0])) + \(CreatureLibrary.displayName(for: parents[1]))")
                        .font(.nunito(.subheadline, .black)).foregroundStyle(theme.muted)
                }
                if let note = CreatureLibrary.catalog.info(kin.species)?.note {
                    Text(note).font(.nunito(.subheadline, .bold)).italic().foregroundStyle(theme.accent)
                        .multilineTextAlignment(.center).padding(.horizontal, 30)
                }
                MorphTags(kin: kin)
                TextField("Name your \(CreatureLibrary.displayName(for: kin.species).lowercased())", text: $name)
                    .font(.nunito(.title3, .extraBold))
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 12).padding(.horizontal, 16)
                    .paperCard(radius: 18)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit(finish)
                    .padding(.horizontal, 40)
                Button(action: finish) { Text("Welcome home").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .padding(.horizontal, 40)
                // The clip uses the name typed so far.
                HatchClipButton(kin: namedKin).id(name)
            }
        }
        .frame(maxWidth: 560)
        .transition(.opacity)
    }

    // MARK: Timing

    private func chargeProgress(_ now: Date) -> Double {
        guard phase == .charging else { return 0 }
        return min(1, now.timeIntervalSince(chargeStart) / chargeDuration)
    }

    /// Mostly still; every ~2.4s a quick double wiggle.
    private static func idleWobble(_ time: TimeInterval) -> Double {
        let u = time.truncatingRemainder(dividingBy: 2.4)
        guard u < 0.5 else { return 0 }
        return sin(u / 0.5 * 4 * .pi) * 7 * (1 - u / 0.5)
    }

    private func tapEgg() {
        guard phase == .waiting, taps < 3 else { return }
        taps += 1
        tapAt = Date()
        UIImpactFeedbackGenerator(style: taps == 3 ? .heavy : .rigid).impactOccurred(intensity: taps == 3 ? 1 : 0.6 + 0.15 * CGFloat(taps))
        Feedback.sound(Feedback.Moment.tap.rawValue)
        // A jolt: squash down and kick sideways, then spring back.
        let dir: Double = taps % 2 == 0 ? -1 : 1
        withAnimation(.spring(response: 0.1, dampingFraction: 0.5)) { kick = reduceMotion ? 0 : 14 * dir; squash = 0.84 }
        Task {
            try? await Task.sleep(for: .seconds(0.09))
            withAnimation(.spring(response: 0.38, dampingFraction: 0.32)) { kick = 0; squash = 1 }
            if taps >= 3 { await charge() }
        }
    }

    private func charge() async {
        try? await Task.sleep(for: .seconds(0.3))
        chargeStart = Date()
        phase = .charging
        if rumble.isAvailable {
            rumble.ramp(duration: chargeDuration)
            try? await Task.sleep(for: .seconds(chargeDuration))
            rumble.stop()
        } else {
            // Older phones: ticks that speed up as it charges.
            let ticks = Int(chargeDuration / 0.12)
            let tick = UIImpactFeedbackGenerator(style: .rigid)
            for i in 0..<ticks {
                tick.impactOccurred(intensity: 0.3 + 0.7 * Double(i) / Double(max(1, ticks)))
                try? await Task.sleep(for: .seconds(max(0.05, 0.16 - 0.1 * Double(i) / Double(max(1, ticks)))))
            }
        }
        // The held breath: everything goes still and silent for a beat. Rarer eggs hold it longer.
        withAnimation(.easeIn(duration: 0.14)) { inhale = true }
        try? await Task.sleep(for: .seconds(0.2 + 0.07 * Double(tier)))
        await burst()
    }

    private func burst() async {
        flash = 1
        bloom = 1
        burstAt = Date()
        if rumble.isAvailable {
            rumble.burst(strength: 0.7 + 0.075 * Float(tier))
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if tier >= 2 { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1) }
        }
        Feedback.sound(tier >= 2 ? Feedback.Moment.rarityReveal.rawValue : Feedback.Moment.hatch.rawValue)
        withAnimation(.spring(response: 0.55, dampingFraction: 0.55)) { phase = .revealed }
        withAnimation(.easeOut(duration: tier >= 3 ? 0.7 : 0.4)) { flash = 0 }
        withAnimation(.easeOut(duration: 0.9).delay(0.08)) { bloom = 0 }
        try? await Task.sleep(for: .seconds(0.45))
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.55)) { showBanner = true }
        try? await Task.sleep(for: .seconds(tier >= 3 ? 0.9 : 0.55))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { showTitle = true }
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { showDetails = true }
    }

    private func finish() {
        store.name(kin.id, name)
        onDone()
    }
}

/// The room the hatch happens in: the page colour, lit from the middle and shaded at the edges like a
/// lamp-lit desk by day and a spotlight in the dark at night. `dim` darkens it for a rare charge-up.
struct HatchBackdrop: View {
    @Environment(\.theme) private var theme
    var glow: Color
    var dim: Double = 0
    var lit = false

    var body: some View {
        let night = theme.isAtlas
        let spot = UnitPoint(x: 0.5, y: 0.36)
        ZStack {
            theme.page
            if night { StarField() }
            // Light falling on the middle of the stage.
            RadialGradient(colors: [(night ? Theme.Palette.indigo : Color.white).opacity(night ? 0.9 : 0.75), .clear],
                           center: spot, startRadius: 10, endRadius: 380)
            // After the reveal the whole room takes a little of the Wanderkin's colour.
            RadialGradient(colors: [glow.opacity(lit ? (night ? 0.28 : 0.2) : 0), .clear], center: spot, startRadius: 0, endRadius: 460)
            // Shade toward the edges.
            RadialGradient(colors: [.clear, (night ? Color.black : Color(hex: 0xB86B3C)).opacity(night ? 0.55 : 0.22)],
                           center: spot, startRadius: 200, endRadius: 640)
            RadialGradient(colors: [Color(hex: 0x120A2E).opacity(dim * 0.35), Color(hex: 0x120A2E).opacity(min(0.92, dim * 1.15))],
                           center: spot, startRadius: 60, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// Everything luminous around the egg, drawn in one Canvas centred on it: drifting dust in the light,
/// light streaming inward while it charges, a ring and chips on each tap, the burst itself (bloom, rings,
/// light spikes, shell chips) and the sparkles that hang around the newborn afterwards.
struct HatchFX: View {
    var time: Double
    var color: Color
    var tier: Int
    /// 0...1 while charging, 0 otherwise.
    var charge: Double
    /// Seconds since the last tap / since the burst.
    var tapAge: Double?
    var burstAge: Double?
    var night: Bool
    /// Reduce Motion: no streaming or flying bits, the glow alone tells the story.
    var still: Bool

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            if !still { drawDust(ctx, size) }
            if charge > 0, !still { drawStreams(ctx, c) }
            if let tapAge, tapAge < 0.5, !still { drawTap(ctx, c, tapAge) }
            if let burstAge {
                if burstAge < 1.6, !still { drawBurst(ctx, c, burstAge) }
                drawSparkles(ctx, c, burstAge)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func dot(_ ctx: GraphicsContext, _ p: CGPoint, _ r: Double, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
    }

    private func drawDust(_ ctx: GraphicsContext, _ size: CGSize) {
        var rng = SeededRNG(seed: 0xD057)
        let tint: Color = night ? Theme.Palette.starlight : Color(hex: 0xF0A85E)
        for _ in 0..<30 {
            let x0 = Double.random(in: 0.1...0.9, using: &rng)
            let y0 = Double.random(in: 0...1, using: &rng)
            let speed = Double.random(in: 0.012...0.035, using: &rng)
            let r = Double.random(in: 1.0...2.4, using: &rng)
            let phase = Double.random(in: 0...6.28, using: &rng)
            let y = Ease.loop(y0 - time * speed)
            let x = x0 + sin(time * 0.45 + phase) * 0.025
            let twinkle = 0.5 + 0.5 * sin(time * 1.3 + phase)
            let a = (0.2 + 0.4 * twinkle) * Ease.pulse(y) * (charge > 0 ? 1 - charge : 1)
            dot(ctx, CGPoint(x: x * size.width, y: y * size.height), r, tint.opacity(a))
        }
    }

    private func drawStreams(_ ctx: GraphicsContext, _ c: CGPoint) {
        var rng = SeededRNG(seed: 0xC4A6)
        let n = 14 + tier * 6
        for _ in 0..<n {
            let angle = Double.random(in: 0...(2 * Double.pi), using: &rng)
            let period = Double.random(in: 0.45...1.0, using: &rng)
            let phase = Double.random(in: 0...1, using: &rng)
            let reach = Double.random(in: 170...330, using: &rng)
            let u = Ease.loop(time / period + phase)
            let fall = u * u
            let r0 = 52 + reach * (1 - fall)
            let len = 8 + 40 * fall
            let a = angle + (1 - u) * 0.6
            let p0 = CGPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0)
            let p1 = CGPoint(x: c.x + cos(a) * (r0 + len), y: c.y + sin(a) * (r0 + len))
            var path = Path()
            path.move(to: p0)
            path.addLine(to: p1)
            let alpha = Ease.pulse(u) * (0.2 + 0.8 * charge)
            ctx.stroke(path, with: .color(color.opacity(alpha)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            ctx.stroke(path, with: .color(Color.white.opacity(alpha * 0.85)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }

    private func drawTap(_ ctx: GraphicsContext, _ c: CGPoint, _ age: Double) {
        let u = Ease.outCubic(age / 0.45)
        let fade = 1 - Ease.clamp(age / 0.45)
        let r = 70 + 90 * u
        let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.92, width: r * 2, height: r * 1.84))
        ctx.stroke(ring, with: .color(color.opacity(0.7 * fade)), lineWidth: 5 * fade + 1)
        ctx.stroke(ring, with: .color(Color.white.opacity(0.6 * fade)), lineWidth: 1.5)
        // A few chips of shell knocked loose.
        var rng = SeededRNG(seed: 0x7A9)
        for _ in 0..<6 {
            let angle = Double.random(in: -2.6 ... -0.5, using: &rng)
            let speed = Double.random(in: 120...240, using: &rng)
            let size = Double.random(in: 2.5...4.5, using: &rng)
            let p = CGPoint(x: c.x + cos(angle) * speed * age, y: c.y - 30 + sin(angle) * speed * age + 520 * age * age)
            dot(ctx, p, size, Color(hex: 0xFFF4DC).opacity(fade))
        }
    }

    private func drawBurst(_ ctx: GraphicsContext, _ c: CGPoint, _ age: Double) {
        // Two rings of light racing outward.
        for k in 0..<2 {
            let t = age - Double(k) * 0.12
            guard t > 0, t < 0.8 else { continue }
            let u = Ease.outQuint(t / 0.8)
            let fade = 1 - Ease.clamp(t / 0.8)
            let r = 50 + (k == 0 ? 330 : 250) * u
            let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.stroke(ring, with: .color(color.opacity(0.9 * fade)), lineWidth: (k == 0 ? 16 : 7) * fade + 1)
            ctx.stroke(ring, with: .color(Color.white.opacity(0.9 * fade)), lineWidth: 2.5 * fade + 0.5)
        }
        // Spikes of light thrown out in every direction.
        if age < 0.7 {
            var rng = SeededRNG(seed: 0x5B1E)
            let u = Ease.outQuint(age / 0.7)
            let fade = 1 - Ease.inCubic(age / 0.7)
            let count = 14 + tier * 3
            for i in 0..<count {
                let angle = Double(i) / Double(count) * 2 * Double.pi + Double.random(in: -0.12...0.12, using: &rng)
                let reach = Double.random(in: 180...340, using: &rng)
                let inner = 40 + reach * u * 0.7
                let outer = 60 + reach * u
                var path = Path()
                path.move(to: CGPoint(x: c.x + cos(angle) * inner, y: c.y + sin(angle) * inner))
                path.addLine(to: CGPoint(x: c.x + cos(angle) * outer, y: c.y + sin(angle) * outer))
                ctx.stroke(path, with: .color(Color.white.opacity(fade)), style: StrokeStyle(lineWidth: 3.5 * fade + 0.5, lineCap: .round))
            }
        }
        // Chips of shell with a little weight to them.
        var rng = SeededRNG(seed: 0x5E11)
        let ink = Theme.Palette.ink
        for i in 0..<12 {
            let angle = Double.random(in: -Double.pi * 0.95 ... -Double.pi * 0.05, using: &rng)
            let speed = Double.random(in: 240...560, using: &rng)
            let spin = Double.random(in: -9...9, using: &rng)
            let size = Double.random(in: 7...15, using: &rng)
            let drag = (1 - exp(-age * 2.4)) / 2.4
            let x = c.x + cos(angle) * speed * drag
            let y = c.y + 20 + sin(angle) * speed * drag + 620 * age * age * 0.5
            let fade = Ease.clamp((1.5 - age) / 0.4)
            var g = ctx
            g.translateBy(x: x, y: y)
            g.rotate(by: .radians(spin * age + Double(i)))
            g.opacity = fade
            var shard = Path()
            shard.move(to: CGPoint(x: -size * 0.6, y: size * 0.45))
            shard.addLine(to: CGPoint(x: size * 0.1, y: -size * 0.6))
            shard.addLine(to: CGPoint(x: size * 0.65, y: size * 0.3))
            shard.closeSubpath()
            g.fill(shard, with: .color(Color(hex: i % 3 == 0 ? 0xF1DDB8 : 0xFFF4DC)))
            g.stroke(shard, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        }
    }

    private func drawSparkles(_ ctx: GraphicsContext, _ c: CGPoint, _ age: Double) {
        var rng = SeededRNG(seed: 0x51A2)
        let appear = Ease.clamp((age - 0.25) / 0.6)
        guard appear > 0 else { return }
        let count = 9 + tier * 4
        for i in 0..<count {
            let angle = Double.random(in: 0...(2 * Double.pi), using: &rng)
            let rx = Double.random(in: 110...190, using: &rng)
            let ry = Double.random(in: 70...170, using: &rng)
            let period = Double.random(in: 1.4...2.8, using: &rng)
            let phase = Double.random(in: 0...1, using: &rng)
            let size = Double.random(in: 5...12, using: &rng) + Double(tier)
            let u = still ? 0.5 : Ease.loop(time / period + phase)
            let life = Ease.pulse(u)
            let p = CGPoint(x: c.x + cos(angle) * rx, y: c.y - 6 + sin(angle) * ry - 16 * u)
            let star = Twinkle.path(center: p, radius: size * life)
            let halo = size * life * 1.5
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - halo, y: p.y - halo, width: halo * 2, height: halo * 2)),
                     with: .color(color.opacity(0.22 * life * appear)))
            ctx.fill(star, with: .color((i % 3 == 0 ? Theme.Palette.goldLight : Color.white).opacity(appear)))
        }
    }
}

/// The two halves of the shell after the burst: the top is thrown up and away, tumbling, and the bottom
/// rocks back and fades where it stood.
struct ShellPop: View {
    let kind: Egg.Kind
    let start: Date

    var body: some View {
        let name = EggArt.fileName(kind)
        TimelineView(Ambient.action) { t in
            let age = t.date.timeIntervalSince(start)
            ZStack {
                EggArt.image(EggArt.exists("shell_bottom_\(name)") ? "shell_bottom_\(name)" : "shell_bottom").resizable().scaledToFit()
                    .rotationEffect(.degrees(sin(age * 9) * 7 * exp(-age * 3)), anchor: UnitPoint(x: 0.5, y: 0.8))
                    .offset(y: 30 * Ease.outCubic(age / 0.3))
                    .opacity(1 - Ease.clamp((age - 0.5) / 0.7))
                EggArt.image(EggArt.exists("shell_top_\(name)") ? "shell_top_\(name)" : "shell_top").resizable().scaledToFit()
                    .rotationEffect(.degrees(-260 * age))
                    .offset(x: -150 * age, y: -520 * age + 760 * age * age)
                    .opacity(1 - Ease.clamp((age - 0.7) / 0.35))
            }
            .aspectRatio(1, contentMode: .fit)
            .opacity(age > 1.4 ? 0 : 1)
        }
    }
}

/// The rarity (or morph) name on a cut-paper ribbon with folded tails; the letters land one by one.
struct RarityBanner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    let color: Color
    var rainbow = false
    var tier = 0
    @State private var landed = false

    var body: some View {
        let letters = Array(text)
        let ink = Theme.Palette.ink
        let plate = RoundedRectangle(cornerRadius: 9, style: .continuous)
        TimelineView(Ambient.smooth(paused: !rainbow && tier < 2)) { t in
            let time = t.date.timeIntervalSinceReferenceDate
            HStack(spacing: 1.5) {
                ForEach(letters.indices, id: \.self) { i in
                    Text(String(letters[i]))
                        .font(.custom(Theme.frauncesBlack, size: 30))
                        .foregroundStyle(.white)
                        .shadow(color: ink.opacity(0.75), radius: 0, x: 0, y: 2.5)
                        .scaleEffect(landed ? 1 : 0.2)
                        .offset(y: landed ? 0 : -18)
                        .opacity(landed ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.5).delay(0.12 + Double(i) * 0.035), value: landed)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 7)
            .background {
                ZStack {
                    // Folded tails behind the plate.
                    HStack {
                        tail(flipped: false)
                        Spacer(minLength: 0)
                        tail(flipped: true)
                    }
                    .padding(.horizontal, -20)
                    .offset(y: 9)
                    plate.fill(ink).offset(y: 5)
                    plate.fill(color)
                    plate.fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0)], startPoint: .top, endPoint: .center))
                    // A stitched inner line.
                    plate.inset(by: 4.5).stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    plate.stroke(ink, lineWidth: 3)
                }
            }
            .hueRotation(.degrees(rainbow ? time * 110 : 0))
            .overlay {
                // A few sparkles winking around the ribbon for rare and up.
                ForEach(0..<(tier >= 2 ? 5 : 0), id: \.self) { i in
                    let spots: [(CGFloat, CGFloat, CGFloat)] = [(-0.56, -0.7, 15), (0.58, -0.5, 11), (-0.42, 0.85, 9), (0.5, 0.9, 13), (0.05, -1.05, 8)]
                    let s = spots[i]
                    let wink = 0.5 + 0.5 * sin(time * 3.2 + Double(i) * 1.7)
                    GeometryReader { geo in
                        Twinkle()
                            .fill(i % 2 == 0 ? Theme.Palette.goldLight : Color.white)
                            .frame(width: s.2 * 2, height: s.2 * 2)
                            .scaleEffect(reduceMotion ? 0.8 : 0.35 + 0.65 * wink)
                            .shadow(color: color.opacity(0.9), radius: 5)
                            .position(x: geo.size.width * (0.5 + s.0 * 0.5), y: geo.size.height * (0.5 + s.1 * 0.5))
                    }
                }
            }
        }
        .onAppear { landed = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func tail(flipped: Bool) -> some View {
        let ink = Theme.Palette.ink
        return RibbonTail()
            .fill(color)
            .overlay(RibbonTail().fill(Color.black.opacity(0.28)))
            .overlay(RibbonTail().stroke(ink, style: StrokeStyle(lineWidth: 3, lineJoin: .round)))
            .frame(width: 40, height: 34)
            .scaleEffect(x: flipped ? -1 : 1)
    }
}

/// One swallow-tailed end of a ribbon (notch on the left).
struct RibbonTail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.32, y: r.midY))
        p.closeSubpath()
        return p
    }
}

/// An expanding ring of light (trades, Elders).
struct Shockwave: View {
    let start: Date
    let color: Color
    var body: some View {
        TimelineView(Ambient.action) { t in
            let u = Ease.outQuint(t.date.timeIntervalSince(start) / 0.8)
            ZStack {
                Circle().stroke(color, lineWidth: 18 * (1 - u) + 2)
                Circle().stroke(.white, lineWidth: 6 * (1 - u) + 1).blur(radius: 2)
            }
            .frame(width: 80 + 520 * u, height: 80 + 520 * u)
            .opacity(1 - u)
            .offset(y: 30)
        }
    }
}

/// Paper confetti thrown up from a point: strips and discs that flip as they tumble (showing a darker
/// back), slow in the air and flutter down. Drawn in one Canvas.
struct ConfettiBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: Date
    let colors: [Color]
    var count = 60
    /// Where the burst starts, as a share of the height from the top.
    var originY: CGFloat = 0.4

    var body: some View {
        TimelineView(Ambient.action) { t in
            let time = t.date.timeIntervalSince(start)
            Canvas { ctx, size in
                guard time < 4.5, !reduceMotion, !colors.isEmpty else { return }
                var rng = SeededRNG(seed: 0x5EED)
                let origin = CGPoint(x: size.width / 2, y: size.height * originY)
                for i in 0..<count {
                    let angle = Double.random(in: -Double.pi * 0.92 ... -Double.pi * 0.08, using: &rng)
                    let speed = Double.random(in: 420...1050, using: &rng)
                    let spin = Double.random(in: -5...5, using: &rng)
                    let flipRate = Double.random(in: 5...11, using: &rng)
                    let w = Double.random(in: 7...12, using: &rng)
                    let sway = Double.random(in: 10...26, using: &rng)
                    let color = colors[i % colors.count]
                    // Air drag slows them; then they flutter down at a paper-ish speed.
                    let drag = (1 - exp(-time * 2.6)) / 2.6
                    let x = origin.x + cos(angle) * speed * drag + sin(time * 2.4 + Double(i)) * sway * min(1, time)
                    let y = origin.y + sin(angle) * speed * drag + 95 * time * time + 40 * time
                    let fade = Ease.clamp((4.2 - time) / 0.9)
                    let flip = cos(time * flipRate + Double(i))
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(spin * time + Double(i)))
                    c.scaleBy(x: 1, y: max(0.12, abs(flip)))
                    c.opacity = fade
                    let strip = i % 3 != 0
                    let rect = CGRect(x: -w / 2, y: strip ? -w * 0.8 : -w / 2, width: w, height: strip ? w * 1.6 : w)
                    let piece = strip ? Path(roundedRect: rect, cornerRadius: 1.5) : Path(ellipseIn: rect)
                    c.fill(piece, with: .color(color))
                    // The back of the paper is a shade darker.
                    if flip < 0 { c.fill(piece, with: .color(Color.black.opacity(0.22))) }
                }
            }
        }
    }
}

/// Small deterministic random generator so confetti looks the same every frame of one burst.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
