import SpriteKit
import SwiftUI

/// Berry Rain: a ready screen (how long today's round is, treat rounds left), the round, and the results.
struct BerryRainView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) private var store

    private enum Phase { case ready, playing, done }
    @State private var phase: Phase = .ready
    @State private var scene: BerryRainScene?
    @State private var score = BerryRainScore()
    @State private var secondsLeft = 0
    @State private var reward: BerryRainReward?
    @State private var round = 0

    var body: some View {
        ZStack {
            SkyBackdrop().ignoresSafeArea()
            // A strip of grass for the buddy to run on.
            VStack { Spacer(); Rectangle().fill(Theme.Palette.sage).frame(height: 90)
                .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.ink).frame(height: 3) } }
                .ignoresSafeArea()
            if let scene, phase != .ready {
                SpriteView(scene: scene, options: [.allowsTransparency]).ignoresSafeArea().id(round)
            }
            VStack {
                hud
                Spacer()
                switch phase {
                case .ready: readyCard
                case .playing: EmptyView()
                case .done: resultCard
                }
                Spacer()
            }
            .padding()
        }
        .foregroundStyle(theme.text)
    }

    private var buddy: Wanderkin? { store.state.buddy ?? store.state.kin.first }

    private var hud: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .buttonStyle(RoundIconButtonStyle())
                .accessibilityLabel("Close")
            Spacer()
            if phase != .ready {
                StickerChip(text: "\(score.points)", systemImage: "basket.fill")
                if score.multiplier > 1 { StickerChip(text: "x\(score.multiplier)", fill: Theme.Palette.gold) }
                StickerChip(text: "\(secondsLeft)s", systemImage: "timer")
            }
        }
    }

    private var readyCard: some View {
        VStack(spacing: 12) {
            Text("Berry Rain").heading(.largeTitle)
            if let buddy {
                Text("Drag to steer \(buddy.name ?? CreatureLibrary.displayName(for: buddy.species)) under the falling treats. Pinecones only break your combo.")
                    .font(.nunito(.subheadline)).multilineTextAlignment(.center)
            }
            HStack(spacing: 10) {
                StickerChip(text: "\(store.berryRoundSeconds)s round", systemImage: "timer")
                StickerChip(text: "Best \(store.berryBest)", systemImage: "trophy.fill")
            }
            Text("Every 500 steps you walk today adds a second, up to 60.")
                .font(.nunito(.caption)).foregroundStyle(theme.muted).multilineTextAlignment(.center)
            Text(store.berryRoundsLeft > 0
                 ? "\(store.berryRoundsLeft) round\(store.berryRoundsLeft == 1 ? "" : "s") left today that fill your treat basket."
                 : "Today's treat rounds are done. Play for fun and high scores!")
                .font(.nunito(.caption, .bold)).multilineTextAlignment(.center)
            Button { start() } label: { Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
                .disabled(buddy == nil)
        }
        .padding(20).frame(maxWidth: 420).paperCard()
    }

    private var resultCard: some View {
        VStack(spacing: 12) {
            Text("\(score.points) points").heading(.largeTitle)
            if reward?.newBest == true {
                Label("New best!", systemImage: "trophy.fill").font(.nunito(.headline, .black)).foregroundStyle(Theme.Palette.gold)
            }
            Text("Best combo: \(score.bestCombo)").font(.nunito(.subheadline, .bold)).foregroundStyle(theme.muted)
            if let reward {
                if reward.treats.isEmpty {
                    Text(reward.rewarded ? "Catch more next time to win treats." : "Played for fun: today's treat rounds are used up.")
                        .font(.nunito(.subheadline)).multilineTextAlignment(.center)
                } else {
                    Text("Into the treat basket:").font(.nunito(.subheadline, .bold))
                    HStack(spacing: 10) {
                        ForEach(reward.treats.sorted { $0.key.rawValue < $1.key.rawValue }, id: \.key) { pair in
                            StickerChip(text: "\(pair.value) \(pair.key.title)")
                        }
                    }
                }
            }
            HStack {
                Button("Done") { dismiss() }.buttonStyle(OutlineButtonStyle())
                Button { start() } label: { Label("Again", systemImage: "arrow.clockwise") }.buttonStyle(InkButtonStyle())
            }
        }
        .padding(20).frame(maxWidth: 420).paperCard()
    }

    private func start() {
        guard let buddy else { return }
        let s = BerryRainScene(size: CGSize(width: 390, height: 844), kin: buddy, roundSeconds: store.berryRoundSeconds)
        s.onScore = { newScore, _, drop in
            score = newScore
            if drop == .starfruit { Feedback.play(.rarityReveal) }
        }
        s.onTick = { secondsLeft = $0 }
        s.onFinish = { final in
            score = final
            reward = store.finishBerryRain(final)
            withAnimation(.spring) { phase = .done }
        }
        score = BerryRainScore()
        reward = nil
        secondsLeft = store.berryRoundSeconds
        round += 1
        scene = s
        phase = .playing
    }
}
