import SwiftUI

/// The hatch reveal: the egg shakes, cracks, pops, and the new Wanderkin hops out. Then you name it.
struct HatchView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    let kin: Wanderkin
    let onDone: () -> Void

    private enum Phase { case shaking, flash, revealed }
    @State private var phase: Phase = .shaking
    @State private var shake = false
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    private var namedKin: Wanderkin {
        var k = kin
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { k.name = String(trimmed.prefix(20)) }
        return k
    }

    private var speciesName: String { CreatureLibrary.title(for: kin) }

    var body: some View {
        ZStack {
            theme.page.ignoresSafeArea()
            if theme.isAtlas { StarField().ignoresSafeArea() }
            // Slowly turning rays behind the egg; they brighten when it pops.
            SunRays(color: theme.isAtlas ? Theme.Palette.gold : Theme.Palette.peach)
                .frame(width: 900, height: 900)
                .opacity(phase == .shaking ? 0.35 : 0.9)
                .offset(y: -120)
                .allowsHitTesting(false)
            VStack(spacing: 16) {
                Spacer(minLength: 20)
                ZStack {
                    if phase == .shaking {
                        EggView(kind: kin.fromEgg, progress: 1)
                            .frame(width: 240)
                            .rotationEffect(.degrees(shake ? 9 : -9), anchor: UnitPoint(x: 0.5, y: 0.8))
                    }
                    if phase != .shaking {
                        CreatureView(kin: kin, animation: .happy, widthShare: 0.8, groundShare: 0.32)
                            .frame(height: 320)
                            .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                        EggShellHalves(kind: kin.fromEgg, burst: phase == .revealed ? 1 : 0)
                            .frame(width: 240)
                            .allowsHitTesting(false)
                    }
                    if phase == .flash {
                        Circle().fill(theme.isAtlas ? Theme.Palette.gold.opacity(0.5) : .white).frame(width: 360).blur(radius: 30).transition(.opacity)
                    }
                }
                .frame(height: 320)

                if phase == .revealed {
                    VStack(spacing: 12) {
                        if theme.isAtlas {
                            Text("It's a \(speciesName)!").heading(.largeTitle).multilineTextAlignment(.center)
                        } else {
                            OutlinedText(text: "It's a \(speciesName)!", font: .custom(Theme.frauncesLogo, size: 36),
                                         fill: Theme.Palette.starlight, outline: Theme.Palette.ink, width: 2.5, drop: 4)
                                .multilineTextAlignment(.center).padding(.horizontal)
                        }
                        if let parents = kin.parentSpecies, parents.count == 2 {
                            Text("\(CreatureLibrary.displayName(for: parents[0])) + \(CreatureLibrary.displayName(for: parents[1]))")
                                .font(.nunito(.subheadline, .black)).foregroundStyle(theme.muted)
                        }
                        if let note = CreatureLibrary.catalog.info(kin.species)?.note {
                            Text(note).font(.nunito(.subheadline, .bold)).italic().foregroundStyle(theme.accent)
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
                        Button(action: finish) {
                            Text("Welcome home").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(InkButtonStyle())
                        .padding(.horizontal, 40)
                        // The clip uses the name typed so far.
                        HatchClipButton(kin: namedKin).id(name)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    Text("Something's hatching...").heading(.title2).foregroundStyle(theme.muted)
                }
                Spacer()
            }
        }
        .task { await play() }
    }

    private func play() async {
        withAnimation(.easeInOut(duration: 0.12).repeatForever(autoreverses: true)) { shake = true }
        try? await Task.sleep(for: .seconds(2.2))
        withAnimation(.easeIn(duration: 0.15)) { phase = .flash }
        try? await Task.sleep(for: .seconds(0.15))
        withAnimation(.spring(response: 0.6, dampingFraction: 0.65)) { phase = .revealed }
    }

    private func finish() {
        store.name(kin.id, name)
        onDone()
    }
}
