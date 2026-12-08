import CoreMotion
import Foundation

/// Where real steps come from. The phone's motion chip counts steps all day, even when
/// the app is closed, and keeps the last 7 days, so the game just asks "how many between A and B?".
protocol StepSource {
    var isAvailable: Bool { get }
    func steps(from start: Date, to end: Date) async throws -> Int
}

final class PedometerStepSource: StepSource {
    private let pedometer = CMPedometer()

    var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    /// True when the player said no to Motion & Fitness access.
    var isDenied: Bool {
        let s = CMPedometer.authorizationStatus()
        return s == .denied || s == .restricted
    }

    func steps(from start: Date, to end: Date) async throws -> Int {
        // The phone only keeps 7 days of history.
        let earliest = end.addingTimeInterval(-7 * 24 * 3600 + 60)
        let from = max(start, earliest)
        guard from < end else { return 0 }
        return try await withCheckedThrowingContinuation { continuation in
            pedometer.queryPedometerData(from: from, to: end) { data, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: data?.numberOfSteps.intValue ?? 0)
                }
            }
        }
    }
}
