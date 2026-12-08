import SwiftUI

/// First launch: the starter nest. Pick one of three plain mystery eggs.
struct NestView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var selected: Int?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Your starter nest").heading(.largeTitle)
            Text("Pick one egg. Steps you already walked today count toward hatching it.")
                .multilineTextAlignment(.center).foregroundStyle(theme.muted).padding(.horizontal)

            HStack(alignment: .bottom, spacing: -10) {
                ForEach(store.engine.starterChoices().indices, id: \.self) { i in
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { selected = i }
                    } label: {
                        EggView(kind: .starter(pattern: i))
                            .frame(width: 120)
                            .scaleEffect(selected == i ? 1.18 : (selected == nil ? 1 : 0.9))
                            .opacity(selected == nil || selected == i ? 1 : 0.55)
                            .offset(y: selected == i ? -12 : 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Mystery egg \(i + 1)")
                }
            }
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
            .background(
                Ellipse().fill(Color(red: 0.62, green: 0.47, blue: 0.32).opacity(0.25))
                    .frame(height: 70).offset(y: 70)
            )

            Button {
                if let selected { store.pickStarter(pattern: selected) }
            } label: {
                Text(selected == nil ? "Tap an egg" : "Take this egg").frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
            .disabled(selected == nil)
            .padding(.horizontal, 32)
            Spacer()
        }
        .themedPage()
    }
}
