import SwiftUI
import UIKit

/// First launch. A short welcome (walk, hatch, collect), then the starter nest at the foot of the den tree:
/// pick one of three plain mystery eggs.
struct NestView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var page = 0
    @State private var selected: Int?
    @State private var appeared = false
    @State private var eggsIn = false

    private static let pages: [(symbol: String, title: String, text: String, color: Color)] = [
        ("figure.walk", "Walk", "Every real step you take is magic here.", Color(hex: 0xFFC93C)),
        ("sparkles", "Hatch", "Steps hatch eggs into Wanderkin, and grow them up.", Color(hex: 0xFF7EB6)),
        ("books.vertical.fill", "Collect", "Pair them to discover hybrids, rare morphs and secret mythics.", Color(hex: 0x8F7CFF)),
    ]

    var body: some View {
        ZStack {
            DenBackdrop(groundRow: 2340, layers: ["sky", "clouds", "back", "front"]).ignoresSafeArea()
            // A soft wash at the top so the words read over the sky.
            LinearGradient(colors: [theme.page.opacity(0.85), theme.page.opacity(0)], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
            if page < Self.pages.count { welcome } else { nest }
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appeared = true } }
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 18) {
            Wordmark(size: 62).padding(.horizontal, 20).scaleEffect(appeared ? 1 : 0.6).opacity(appeared ? 1 : 0).padding(.top, 40)
            Spacer()
            let p = Self.pages[page]
            VStack(spacing: 14) {
                // A little scene from the game itself instead of an icon.
                pageArt(page)
                    .frame(height: 150)
                    .background {
                        Circle().fill(p.color.opacity(0.28)).frame(width: 170, height: 170).blur(radius: 18)
                        Ellipse().fill(Theme.Palette.ink.opacity(0.12)).frame(width: 150, height: 16).offset(y: 62)
                    }
                Text(p.title).heading(.largeTitle)
                Text(p.text).font(.nunito(.title3, .bold)).foregroundStyle(theme.muted)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    ForEach(0..<Self.pages.count, id: \.self) { i in
                        Capsule().fill(i == page ? p.color : theme.muted.opacity(0.3))
                            .frame(width: i == page ? 22 : 8, height: 8)
                    }
                }
                .padding(.top, 4)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { page += 1 }
                } label: {
                    Text(page == Self.pages.count - 1 ? "Find my first egg" : "Next").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: 460)
            .paperCard(radius: 28)
            .padding(.horizontal, 22)
            .id(page)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            Spacer().frame(height: 40)
        }
    }

    /// Walk: a fox out walking. Hatch: an egg about to crack, light showing. Collect: three very different Wanderkin.
    @ViewBuilder private func pageArt(_ page: Int) -> some View {
        switch page {
        case 0:
            CreatureView(species: "fox", animation: .walk, strolls: false, widthShare: 0.62, groundShare: 0.36)
        case 1:
            ZStack {
                EggView(kind: .starter(pattern: 0), progress: 0.8, wobble: true)
                EggCrackGlow(kind: .starter(pattern: 0), progress: 0.8, color: Color(hex: 0xFFC96B), intensity: 0.8)
            }
            .frame(width: 150)
        default:
            HStack(spacing: -34) {
                CreatureThumbnail(species: "owlcat").frame(width: 120, height: 110).rotationEffect(.degrees(-6))
                CreatureThumbnail(species: "emberfox").frame(width: 138, height: 126).zIndex(1)
                CreatureThumbnail(species: "axolotl").frame(width: 120, height: 110).rotationEffect(.degrees(6))
            }
        }
    }

    // MARK: Nest

    private var nest: some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                Text("Your starter nest").heading(.largeTitle)
                Text("Pick one egg. Every step you take from now on helps it hatch.")
                    .font(.nunito(.body, .bold)).multilineTextAlignment(.center).foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 24).padding(.top, 34)
            Spacer()
            ZStack(alignment: .bottom) {
                if let selected {
                    SunRays(color: Theme.Palette.gold)
                        .frame(width: 600, height: 600)
                        .offset(x: CGFloat(selected - 1) * 112, y: 230)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
                // The woven nest the eggs sit in.
                Ellipse().fill(Color(hex: 0xB5854F))
                    .overlay(Ellipse().stroke(Theme.Palette.ink, lineWidth: 4))
                    .overlay(Ellipse().fill(Color(hex: 0x8A5F33)).padding(.horizontal, 26).padding(.top, 10).padding(.bottom, 26))
                    .frame(width: 360, height: 90)
                    .offset(y: 20)
                HStack(alignment: .bottom, spacing: -6) {
                    ForEach(store.engine.starterChoices().indices, id: \.self) { i in
                        egg(i)
                    }
                }
                .padding(.bottom, 26)
            }
            .frame(height: 260)
            Button {
                guard let selected else { return }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                store.pickStarter(pattern: selected)
            } label: {
                Text(selected == nil ? "Tap an egg" : "Take this egg").frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
            .disabled(selected == nil)
            .frame(maxWidth: 460)
            .padding(.horizontal, 32).padding(.bottom, 30)
        }
        .transition(.opacity)
        .onAppear { eggsIn = true }
    }

    private func egg(_ i: Int) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { selected = i }
        } label: {
            TimelineView(.animation(minimumInterval: 1 / 30)) { t in
                // Each egg bobs gently, out of step with the others; the picked one hops.
                let time = t.date.timeIntervalSinceReferenceDate + Double(i) * 0.7
                let hop = selected == i ? abs(sin(time * 3.2)) * 10 : 0
                EggView(kind: .starter(pattern: i))
                    .frame(width: 120)
                    .rotationEffect(.degrees(selected == nil ? sin(time * 1.6) * 3 : 0), anchor: UnitPoint(x: 0.5, y: 0.8))
                    .offset(y: -hop)
            }
            .scaleEffect(selected == i ? 1.2 : (selected == nil ? 1 : 0.88), anchor: .bottom)
            .saturation(selected == nil || selected == i ? 1 : 0.5)
            .opacity(selected == nil || selected == i ? 1 : 0.7)
            .shadow(color: selected == i ? Theme.Palette.gold.opacity(0.7) : .clear, radius: 18)
            .offset(y: eggsIn ? 0 : 300)
            .animation(.spring(response: 0.6, dampingFraction: 0.6).delay(Double(i) * 0.08), value: eggsIn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mystery egg \(i + 1)")
    }
}
