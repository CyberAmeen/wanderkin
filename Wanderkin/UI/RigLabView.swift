import SpriteKit
import SwiftUI

/// Rig Lab (developer screen): pick an animal, pick an animation, tap the animal to make it happy.
struct RigLabView: View {
    @State private var scene: CreatureScene = {
        let s = CreatureScene(size: CGSize(width: 390, height: 600))
        return s
    }()
    @State private var creatures: [String] = CreatureLibrary.availableCreatures
    @State private var selected: String = "fox"
    @State private var animation: AnimationName = .idle
    @State private var showPivots = false
    @State private var stroll = true
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 0) {
            SpriteView(scene: scene, debugOptions: [.showsFPS, .showsNodeCount])
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 12) {
                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.red)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(creatures, id: \.self) { name in
                            Button(CreatureLibrary.displayName(for: name)) { selected = name }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(selected == name ? Color.orange.opacity(0.2) : Color(.secondarySystemBackground))
                                .foregroundStyle(Color.primary)
                                .clipShape(Capsule())
                        }
                    }
                }

                HStack(spacing: 8) {
                    ForEach(AnimationName.allCases, id: \.self) { name in
                        Button {
                            animation = name
                            scene.play(name)
                        } label: {
                            Text(name.rawValue.capitalized)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(animation == name ? Color.orange : Color(.secondarySystemBackground))
                                .foregroundStyle(animation == name ? Color.white : Color.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                HStack {
                    Toggle("Pivots", isOn: $showPivots)
                    Toggle("Stroll", isOn: $stroll)
                }
                .font(.subheadline)

                Text("Tap the animal to make it happy.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
            .background(Color(.systemBackground))
        }
        .onAppear {
            scene.onAnimationChange = { name in animation = name }
            scene.onError = { text in errorText = text }
            if !creatures.contains(selected), let first = creatures.first { selected = first }
            scene.showCreature(named: selected, playing: animation)
        }
        .onChange(of: selected) { _, name in scene.showCreature(named: name, playing: animation) }
        .onChange(of: showPivots) { _, on in scene.showsPivots = on }
        .onChange(of: stroll) { _, on in scene.strolls = on }
    }
}
