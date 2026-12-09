import AVFoundation
import UIKit

/// One place for the "feel" of big moments: a haptic now, and a sound once the sound files exist.
/// Drop Sounds/<moment>.caf (or .m4a/.wav) into Resources and it plays, mixed with the player's own music.
enum Feedback {
    enum Moment: String {
        case hatch, rarityReveal, tradeComplete, elder, tripHome, tap
    }

    private static var players: [String: AVAudioPlayer] = [:]
    private static var sessionReady = false

    static func play(_ m: Moment) {
        switch m {
        case .hatch, .elder: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .rarityReveal: UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1)
        case .tradeComplete: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .tripHome: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        sound(m.rawValue)
    }

    /// Just the sound (for screens that already do their own haptics, like the hatch).
    static func sound(_ name: String) {
        if let p = players[name] { p.currentTime = 0; p.play(); return }
        guard let url = ["caf", "m4a", "wav"].lazy.compactMap({
            Bundle.main.url(forResource: name, withExtension: $0, subdirectory: "Sounds")
        }).first else { return }
        if !sessionReady {
            // Ambient: respects the silent switch and never stops the player's music.
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            sessionReady = true
        }
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        players[name] = p
        p.play()
    }
}
