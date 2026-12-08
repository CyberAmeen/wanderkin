import SwiftUI

/// The hatch reveal: the egg shakes, cracks, pops, and the new Wanderkin hops out. Then you name it.
struct HatchView: View {
    @Environment(GameStore.self) private var store
    let kin: Wanderkin
    let onDone: () -> Void

    private enum Phase { case shaking, flash, revealed }
    @State private var phase: Phase = .shaking
    @State private var shake = false
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    private var speciesName: String { CreatureLibrary.displayName(for: kin.species) }

    var body: some View {
        ZStack {
            Color(red: 250 / 255, green: 246 / 255, blue: 238 / 255).ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer(minLength: 20)
                ZStack {
                    if phase == .shaking {
                        EggView(kind: kin.fromEgg, progress: 1)
                            .frame(width: 240)
                            .rotationEffect(.degrees(shake ? 9 : -9), anchor: UnitPoint(x: 0.5, y: 0.8))
                    }
                    if phase != .shaking {
                        CreatureView(species: kin.species, animation: .happy, widthShare: 0.8, groundShare: 0.32)
                            .frame(height: 320)
                            .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                        EggShellHalves(kind: kin.fromEgg, burst: phase == .revealed ? 1 : 0)
                            .frame(width: 240)
                            .allowsHitTesting(false)
                    }
                    if phase == .flash {
                        Circle().fill(.white).frame(width: 360).blur(radius: 30).transition(.opacity)
                    }
                }
                .frame(height: 320)

                if phase == .revealed {
                    VStack(spacing: 12) {
                        Text("It's a \(speciesName)!").font(.largeTitle.bold()).multilineTextAlignment(.center)
                        if let parents = kin.parentSpecies, parents.count == 2 {
                            Text("\(CreatureLibrary.displayName(for: parents[0])) + \(CreatureLibrary.displayName(for: parents[1]))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let note = CreatureLibrary.catalog.info(kin.species)?.note {
                            Text(note).font(.subheadline.italic()).foregroundStyle(.purple)
                        }
                        if kin.isFirstKin {
                            Label("First Kin", systemImage: "star.circle.fill")
                                .font(.headline).foregroundStyle(.orange)
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(Color.orange.opacity(0.15), in: Capsule())
                        }
                        TextField("Name your \(speciesName.lowercased())", text: $name)
                            .textFieldStyle(.roundedBorder).font(.title3)
                            .multilineTextAlignment(.center)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit(finish)
                            .padding(.horizontal, 40)
                        Button(action: finish) {
                            Text("Welcome home").font(.headline).frame(maxWidth: .infinity).padding()
                                .background(Color.orange).foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .padding(.horizontal, 40)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    Text("Something's hatching...").font(.title2.bold()).foregroundStyle(.secondary)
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
