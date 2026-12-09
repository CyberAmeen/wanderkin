import SwiftUI
import UIKit

/// The hatch: the egg arrives, you tap it to crack it open (three taps), it charges up with light in its
/// rarity colour, bursts in a flash with a shockwave and confetti, and the new Wanderkin pops out under
/// a rarity banner. Rarer hatches build up longer and celebrate harder (dimmed room, more confetti,
/// rainbow rays for mythics and morphs). Then you name it.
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
    @State private var burstAt: Date?
    @State private var flash: Double = 0
    @State private var showBanner = false
    @State private var showDetails = false
    @State private var name = ""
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
        case .cloud?: Color(hex: 0xEAF4FF)
        case .starlit?: Theme.Palette.gold
        case nil: rarity.color
        }
    }
    private var rainbow: Bool { tier >= 4 || kin.morph == .starlit }
    private var chargeDuration: Double { 1.1 + 0.35 * Double(tier) }

    var body: some View {
        ZStack {
            theme.page.ignoresSafeArea()
            if theme.isAtlas { StarField().ignoresSafeArea() }
            // Rare hatches dim the room while they charge, so the burst lands harder.
            Color.black.opacity(phase == .charging && tier >= 2 ? 0.18 * Double(tier) : 0)
                .ignoresSafeArea().animation(.easeInOut(duration: 0.8), value: phase)

            rays
            VStack(spacing: 14) {
                Spacer(minLength: 16)
                stage.frame(height: 330)
                if phase == .revealed { details } else { prompt }
                Spacer()
            }
            if let burstAt {
                ConfettiBurst(start: burstAt, colors: confettiColors, count: 40 + tier * 22, originY: 0.36)
                    .ignoresSafeArea().allowsHitTesting(false)
            }
            // Reduce Motion also softens the white flash (no full-screen strobe).
            Color.white.opacity(reduceMotion ? flash * 0.35 : flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .task {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.55)) { dropIn = true }
            try? await Task.sleep(for: .seconds(0.6))
            phase = .waiting
        }
    }

    // MARK: Pieces

    private var rays: some View {
        let lit = phase == .revealed
        return ZStack {
            SunRays(color: phase == .waiting || phase == .arriving ? (theme.isAtlas ? Theme.Palette.gold : Theme.Palette.peach) : glow)
                .frame(width: 900, height: 900)
                .opacity(lit ? 0.95 : phase == .charging ? 0.7 : 0.3)
                .hueRotation(.degrees(0))
            if rainbow && lit {
                TimelineView(.animation(minimumInterval: 1 / 30)) { t in
                    SunRays(color: .red, count: 24)
                        .frame(width: 900, height: 900)
                        .hueRotation(.degrees(t.date.timeIntervalSinceReferenceDate * 90))
                        .blendMode(.plusLighter).opacity(0.45)
                }
            }
        }
        .offset(y: -130)
        .animation(.easeInOut(duration: 0.6), value: phase)
        .allowsHitTesting(false)
    }

    private var stage: some View {
        ZStack {
            // Glow building behind the egg in the rarity colour.
            TimelineView(.animation(minimumInterval: 1 / 60)) { t in
                let c = chargeProgress(t.date)
                Circle().fill(RadialGradient(colors: [glow.opacity(0.9), glow.opacity(0.3), .clear], center: .center,
                                             startRadius: 0, endRadius: 170))
                    .frame(width: 340, height: 340)
                    .scaleEffect(phase == .revealed ? 1.25 : 0.5 + 0.8 * c)
                    .opacity(phase == .revealed ? 0.55 : phase == .charging ? 0.35 + 0.65 * c : 0.25 * Double(taps))
                    .blur(radius: 8)
            }
            .offset(y: 10)

            if phase != .revealed {
                TimelineView(.animation(minimumInterval: 1 / 60)) { t in
                    let c = chargeProgress(t.date)
                    let time = t.date.timeIntervalSinceReferenceDate
                    // Idle: a hop-wiggle every couple of seconds asks to be tapped. Charging: shaking harder and faster.
                    // Reduce Motion: no wobble or shake; the glow and brightness still show the charge.
                    let idle = phase == .waiting && !reduceMotion ? Self.idleWobble(time) : 0
                    let shake = phase == .charging && !reduceMotion ? sin(time * (40 + 30 * c)) * (3 + 11 * c) : 0
                    EggView(kind: kin.fromEgg, progress: crackProgress)
                        .frame(width: 230)
                        .scaleEffect(x: 2 - squash, y: squash, anchor: .bottom)
                        .scaleEffect(phase == .charging ? 1 + 0.08 * c : 1, anchor: .bottom)
                        .rotationEffect(.degrees(kick + idle + shake), anchor: UnitPoint(x: 0.5, y: 0.8))
                        .brightness(phase == .charging ? 0.25 * c : 0)
                }
                .offset(y: dropIn ? 0 : -520)
                .contentShape(Rectangle())
                .onTapGesture(perform: tapEgg)
                .accessibilityLabel("Egg. Tap to crack it open.")
                .accessibilityAddTraits(.isButton)
            } else {
                CreatureView(kin: kin, animation: .happy, widthShare: 0.8, groundShare: 0.32)
                    .frame(height: 330)
                    .transition(.scale(scale: 0.1, anchor: .bottom).combined(with: .opacity))
                EggShellHalves(kind: kin.fromEgg, burst: 1)
                    .frame(width: 230).allowsHitTesting(false)
                    .transition(.identity)
            }
            if let burstAt, !reduceMotion { Shockwave(start: burstAt, color: glow).allowsHitTesting(false) }
            if showBanner {
                RarityBanner(text: bannerText, color: glow, rainbow: rainbow, tier: tier)
                    .offset(y: -150)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
    }

    private var bannerText: String {
        switch kin.morph {
        case .shadow?: "SHADOW!"
        case .cloud?: "CLOUD!"
        case .starlit?: "STARLIT!"
        case nil: rarity.title.uppercased() + "!"
        }
    }

    private var confettiColors: [Color] {
        let base: [Color] = [glow, Theme.Palette.gold, .white]
        return rainbow ? base + Rarity.allCases.map(\.color) + [Color(hex: 0xFF7EB6)] : base + [glow.opacity(0.7), Color(hex: 0xFF7EB6)]
    }

    private var crackProgress: Double { [0.0, 0.6, 0.8, 0.95][min(taps, 3)] }

    private var prompt: some View {
        VStack(spacing: 6) {
            Text(phase == .charging ? "Here it comes..." : taps == 0 ? "Tap the egg!" : ["", "Again!", "One more!", ""][min(taps, 3)])
                .heading(.title2)
                .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : theme.text)
                .contentTransition(.numericText())
                .animation(.spring, value: taps)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(i < taps ? glow : theme.muted.opacity(0.3)).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(theme.isAtlas ? Theme.Palette.gold.opacity(0.6) : Theme.Palette.ink, lineWidth: 1.5))
                }
            }
            .opacity(phase == .charging ? 0 : 1)
        }
    }

    private var details: some View {
        VStack(spacing: 12) {
            if theme.isAtlas {
                Text("It's a \(speciesName)!").heading(.largeTitle).multilineTextAlignment(.center)
            } else {
                OutlinedText(text: "It's a \(speciesName)!", font: .custom(Theme.frauncesLogo, size: 36),
                             fill: Theme.Palette.starlight, outline: Theme.Palette.ink, width: 2.5, drop: 4)
                    .multilineTextAlignment(.center).padding(.horizontal)
            }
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
        .transition(.move(edge: .bottom).combined(with: .opacity))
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
        guard phase == .waiting else { return }
        taps += 1
        UIImpactFeedbackGenerator(style: taps == 3 ? .heavy : .medium).impactOccurred()
        // A jolt: squash down and kick sideways, then spring back.
        let dir: Double = taps % 2 == 0 ? -1 : 1
        withAnimation(.spring(response: 0.12, dampingFraction: 0.5)) { kick = reduceMotion ? 0 : 16 * dir; squash = 0.86 }
        Task {
            try? await Task.sleep(for: .seconds(0.1))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.35)) { kick = 0; squash = 1 }
            if taps >= 3 { await charge() }
        }
    }

    private func charge() async {
        try? await Task.sleep(for: .seconds(0.25))
        chargeStart = Date()
        phase = .charging
        // Rumble: haptic ticks that speed up as it charges.
        let ticks = Int(chargeDuration / 0.12)
        let rumble = UIImpactFeedbackGenerator(style: .rigid)
        for i in 0..<ticks {
            rumble.impactOccurred(intensity: 0.3 + 0.7 * Double(i) / Double(max(1, ticks)))
            try? await Task.sleep(for: .seconds(max(0.05, 0.16 - 0.1 * Double(i) / Double(max(1, ticks)))))
        }
        await burst()
    }

    private func burst() async {
        flash = 1
        burstAt = Date()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if tier >= 2 { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1) }
        Feedback.sound(tier >= 2 ? Feedback.Moment.rarityReveal.rawValue : Feedback.Moment.hatch.rawValue)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { phase = .revealed }
        withAnimation(.easeOut(duration: tier >= 3 ? 0.9 : 0.5)) { flash = 0 }
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { showBanner = true }
        try? await Task.sleep(for: .seconds(tier >= 3 ? 1.0 : 0.6))
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { showDetails = true }
    }

    private func finish() {
        store.name(kin.id, name)
        onDone()
    }
}

/// A chunky candy ribbon with the rarity (or morph) name, ink outline, bevel and sparkles.
struct RarityBanner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    let color: Color
    var rainbow = false
    var tier = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { t in
            let time = t.date.timeIntervalSinceReferenceDate
            ZStack {
                // Orbiting sparkles for rare and up.
                ForEach(0..<(tier >= 2 ? 6 : 0), id: \.self) { i in
                    let a = (reduceMotion ? 0 : time * 1.4) + Double(i) / 6 * 2 * .pi
                    Image(systemName: "sparkle")
                        .font(.system(size: 14 + CGFloat(i % 3) * 4, weight: .black))
                        .foregroundStyle(i % 2 == 0 ? Theme.Palette.gold : .white)
                        .offset(x: cos(a) * 130, y: sin(a) * 34)
                        .opacity(0.5 + 0.5 * sin(time * 4 + Double(i)))
                }
                Text(text)
                    .font(.custom(Theme.frauncesBlack, size: 30))
                    .tracking(1.5)
                    .foregroundStyle(.white)
                    .shadow(color: Theme.Palette.ink.opacity(0.6), radius: 0, x: 0, y: 2)
                    .padding(.horizontal, 26).padding(.vertical, 8)
                    .background {
                        let shape = Capsule()
                        ZStack {
                            shape.fill(Theme.Palette.ink).offset(y: 5)
                            shape.fill(color)
                            shape.fill(.white.opacity(0.35)).frame(height: 10).padding(.horizontal, 16).padding(.top, 5)
                                .frame(maxHeight: .infinity, alignment: .top)
                            shape.stroke(Theme.Palette.ink, lineWidth: 3)
                        }
                    }
                    .hueRotation(.degrees(rainbow ? time * 120 : 0))
                    .scaleEffect(1 + 0.04 * sin(time * 5))
            }
        }
        .accessibilityLabel(text)
    }
}

/// An expanding ring of light from the burst.
struct Shockwave: View {
    let start: Date
    let color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { t in
            let u = min(1, t.date.timeIntervalSince(start) / 0.7)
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

/// Confetti that bursts up from a point and falls with gravity, tumbling. Drawn in one Canvas.
struct ConfettiBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: Date
    let colors: [Color]
    var count = 60
    /// Where the burst starts, as a share of the height from the top.
    var originY: CGFloat = 0.4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { t in
            let time = t.date.timeIntervalSince(start)
            Canvas { ctx, size in
                guard time < 4, !reduceMotion else { return }
                var rng = SeededRNG(seed: 0x5EED)
                let origin = CGPoint(x: size.width / 2, y: size.height * originY)
                for i in 0..<count {
                    let angle = Double.random(in: -.pi * 0.95 ... -.pi * 0.05, using: &rng)
                    let speed = Double.random(in: 380...980, using: &rng)
                    let spin = Double.random(in: -12...12, using: &rng)
                    let w = Double.random(in: 7...13, using: &rng)
                    let kind = i % 3
                    let color = colors[i % colors.count]
                    // Air drag slows them; gravity pulls them down; a sway as they fall.
                    let drag = 1 - exp(-time * 2.2)
                    let x = origin.x + cos(angle) * speed / 2.2 * drag + sin(time * 3 + Double(i)) * 14 * min(1, time)
                    let y = origin.y + sin(angle) * speed / 2.2 * drag + 260 * time * time * 0.5
                    let fade = max(0, min(1, (3.6 - time) / 0.8))
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(spin * time))
                    c.opacity = fade
                    let rect = CGRect(x: -w / 2, y: -w / 4, width: w, height: kind == 0 ? w / 2 : w)
                    switch kind {
                    case 0: c.fill(Path(rect), with: .color(color))
                    case 1: c.fill(Path(ellipseIn: rect), with: .color(color))
                    default:
                        // A little four-point star.
                        var p = Path()
                        let r = w * 0.7
                        for k in 0..<8 {
                            let a = Double(k) / 8 * 2 * .pi
                            let rr = k % 2 == 0 ? r : r * 0.35
                            let pt = CGPoint(x: cos(a) * rr, y: sin(a) * rr)
                            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        }
                        p.closeSubpath()
                        c.fill(p, with: .color(color))
                    }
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
