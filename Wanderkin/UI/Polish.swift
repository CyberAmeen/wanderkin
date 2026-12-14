import CoreHaptics
import CoreMotion
import SwiftUI
import UIKit

// Shared "feel" pieces for the Dec 14 2026 polish pass: a hand-cut sparkle, easing curves, a real
// haptic rumble, and a gentle tilt reading from the phone so foil and star layers can react to it.

// MARK: Sparkle

/// A four-point sparkle with curved, pinched sides (drawn, not an SF Symbol, so it matches the inked art).
struct Twinkle: Shape {
    /// How far the waist is pulled in: 0 = a thin cross, 0.5 = almost a diamond.
    var pinch: CGFloat = 0.22

    func path(in r: CGRect) -> Path {
        Twinkle.path(center: CGPoint(x: r.midX, y: r.midY), radius: min(r.width, r.height) / 2, pinch: pinch)
    }

    static func path(center c: CGPoint, radius: CGFloat, pinch: CGFloat = 0.22) -> Path {
        var p = Path()
        let tips: [CGFloat] = [-.pi / 2, 0, .pi / 2, .pi]
        p.move(to: CGPoint(x: c.x + cos(tips[0]) * radius, y: c.y + sin(tips[0]) * radius))
        for k in 1...4 {
            let a = tips[k % 4]
            let mid = tips[k - 1] + .pi / 4
            let control = CGPoint(x: c.x + cos(mid) * radius * pinch, y: c.y + sin(mid) * radius * pinch)
            p.addQuadCurve(to: CGPoint(x: c.x + cos(a) * radius, y: c.y + sin(a) * radius), control: control)
        }
        p.closeSubpath()
        return p
    }
}

// MARK: Frame budget

/// How often the ambient effects redraw. Slow, soft things (flicker, drifting dust) don't need 60 frames a
/// second, and screenshot runs on the cloud simulator (no graphics chip) draw one still frame instead.
enum Ambient {
    static var still: Bool { DemoMode.isOn }
    /// Slow ambience: lights, dust, clouds.
    static func slow(paused: Bool = false) -> AnimationTimelineSchedule {
        .animation(minimumInterval: 1.0 / 20, paused: paused || still)
    }
    /// Things the eye follows (card foil, sparkles).
    static func smooth(paused: Bool = false) -> AnimationTimelineSchedule {
        .animation(minimumInterval: 1.0 / 30, paused: paused || still)
    }
    /// Action (the hatch). Screenshot runs drop to a few frames a second so the simulator keeps up.
    static var action: AnimationTimelineSchedule {
        .animation(minimumInterval: still ? 1.0 / 6 : 1.0 / 60, paused: false)
    }
}

// MARK: Easing

enum Ease {
    static func clamp(_ u: Double) -> Double { max(0, min(1, u)) }
    static func outCubic(_ u: Double) -> Double { let v = 1 - clamp(u); return 1 - v * v * v }
    static func outQuint(_ u: Double) -> Double { let v = 1 - clamp(u); return 1 - v * v * v * v * v }
    static func inCubic(_ u: Double) -> Double { let v = clamp(u); return v * v * v }
    static func inOut(_ u: Double) -> Double { let v = clamp(u); return v * v * (3 - 2 * v) }
    /// Overshoots a little, then settles.
    static func outBack(_ u: Double) -> Double {
        let v = clamp(u) - 1
        return 1 + 2.4 * v * v * v + 1.4 * v * v
    }
    /// 0 → 1 → 0 over the life of something.
    static func pulse(_ u: Double) -> Double { sin(.pi * clamp(u)) }
    /// The fractional part, always 0..<1.
    static func loop(_ x: Double) -> Double { let f = x.truncatingRemainder(dividingBy: 1); return f < 0 ? f + 1 : f }
}

// MARK: Haptics

/// A rising rumble for charge-ups (Core Haptics), with a quiet fallback on phones without it.
final class HapticRumble {
    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
    }

    var isAvailable: Bool { engine != nil }

    /// A continuous buzz that grows stronger and sharper over `duration`, then stops dead.
    func ramp(duration: Double) {
        guard let engine else { return }
        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: 1)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [intensity, sharpness],
                                  relativeTime: 0, duration: duration)
        let grow = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.12),
            CHHapticParameterCurve.ControlPoint(relativeTime: duration * 0.6, value: 0.45),
            CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: 1),
        ], relativeTime: 0)
        let sharpen = CHHapticParameterCurve(parameterID: .hapticSharpnessControl, controlPoints: [
            CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: -0.4),
            CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: 0.6),
        ], relativeTime: 0)
        do {
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [grow, sharpen])
            let made = try engine.makePlayer(with: pattern)
            try engine.start()
            try made.start(atTime: CHHapticTimeImmediate)
            player = made
        } catch {
            player = nil
        }
    }

    /// One sharp knock followed by a few fading taps, like something bursting and settling.
    func burst(strength: Float) {
        guard let engine else { return }
        var events: [CHHapticEvent] = []
        let knocks: [(Double, Float, Float)] = [(0, 1, 0.9), (0.09, 0.55, 0.5), (0.2, 0.35, 0.35), (0.34, 0.2, 0.2)]
        for k in knocks {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: k.1 * strength),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: k.2),
            ], relativeTime: k.0))
        }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let made = try engine.makePlayer(with: pattern)
            try engine.start()
            try made.start(atTime: CHHapticTimeImmediate)
        } catch {}
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
    }
}

// MARK: Tilt

/// How the phone is tipped right now, smoothed, from -1 to 1 on each axis (0 = how it was held when
/// the screen opened). Cards use it to shift their foil and star layers. Needs no permission.
@Observable final class MotionTilt {
    var x: Double = 0
    var y: Double = 0
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var restRoll: Double?
    @ObservationIgnored private var restPitch: Double?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let attitude = motion?.attitude else { return }
            let roll = attitude.roll, pitch = attitude.pitch
            let r0 = self.restRoll ?? roll, p0 = self.restPitch ?? pitch
            // Drift the resting pose toward wherever the phone settles, so the card re-centres itself.
            self.restRoll = r0 + (roll - r0) * 0.012
            self.restPitch = p0 + (pitch - p0) * 0.012
            let tx = max(-1, min(1, (roll - r0) / 0.45))
            let ty = max(-1, min(1, (pitch - p0) / 0.45))
            self.x += (tx - self.x) * 0.22
            self.y += (ty - self.y) * 0.22
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        restRoll = nil
        restPitch = nil
        x = 0
        y = 0
    }
}
