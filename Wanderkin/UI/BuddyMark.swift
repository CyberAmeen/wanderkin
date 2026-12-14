import SwiftUI

/// Your walking buddy stands out wherever kin are listed (Amin, Dec 13: "it should be more visually apparent which
/// kin you're currently walking"): a gold frame that glows softly, and a "Walking" pill on the top-left corner.
/// The den does the same with a gold ring on the grass and a badge over the buddy's head (DenScene.buddyID).
struct BuddyMark: ViewModifier {
    let active: Bool
    var cornerRadius: CGFloat = 16
    @State private var glow = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(Theme.Palette.gold, lineWidth: 3.5)
                        .shadow(color: Theme.Palette.gold.opacity(glow ? 0.9 : 0.35), radius: glow ? 9 : 4)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if active { BuddyPill().offset(x: -6, y: -8).allowsHitTesting(false) }
            }
            .onAppear {
                guard active else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true }
            }
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityHint(active ? "Your walking buddy" : "")
    }
}

/// The little gold "Walking" pill (also on the den tag).
struct BuddyPill: View {
    var body: some View {
        Label("Walking", systemImage: "figure.walk")
            .font(.nunito(.caption2, .black))
            .foregroundStyle(Theme.Palette.ink)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(Theme.Palette.gold))
            .overlay(Capsule().stroke(Theme.Palette.ink, lineWidth: 1.5))
            .fixedSize()
    }
}

extension View {
    func buddyMark(_ active: Bool, cornerRadius: CGFloat = 16) -> some View {
        modifier(BuddyMark(active: active, cornerRadius: cornerRadius))
    }
}
