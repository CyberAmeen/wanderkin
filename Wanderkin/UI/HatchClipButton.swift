import SwiftUI

/// "Make hatch clip": renders the 9:16 hatch video, then turns into a one-tap share button.
struct HatchClipButton: View {
    let kin: Wanderkin
    @State private var url: URL?
    @State private var progress: Double?
    @State private var failed = false

    var body: some View {
        Group {
            if let url {
                ShareLink(item: url, preview: SharePreview("\(kin.name ?? "My Wanderkin") hatched!")) {
                    Label("Share hatch clip", systemImage: "play.rectangle.fill")
                }
                .buttonStyle(InkButtonStyle(compact: true))
            } else if let progress {
                HStack(spacing: 10) {
                    ProgressView(value: progress).frame(width: 120)
                    Text("Making clip…").font(.nunito(.caption, .bold))
                }
            } else {
                Button("Make hatch clip", systemImage: "film") { make() }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
        .alert("Couldn't make the clip", isPresented: $failed) { Button("OK") {} }
    }

    private func make() {
        progress = 0
        Task {
            do {
                url = try await HatchClip.render(kin: kin) { p in progress = p }
            } catch {
                failed = true
            }
            progress = nil
        }
    }
}
