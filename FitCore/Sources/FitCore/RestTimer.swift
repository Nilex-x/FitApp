import Foundation

/// Chrono de repos fondé sur une date de fin : il reste juste en arrière-plan.
public struct RestTimer: Codable, Hashable, Sendable {
    public private(set) var startDate: Date
    public private(set) var endDate: Date
    /// Renseigné uniquement en pause.
    public private(set) var pausedRemaining: TimeInterval?

    public init(duration: TimeInterval, now: Date) {
        startDate = now
        endDate = now.addingTimeInterval(duration)
    }

    public var isPaused: Bool { pausedRemaining != nil }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, pausedRemaining ?? endDate.timeIntervalSince(now))
    }

    public func isFinished(at now: Date) -> Bool { !isPaused && remaining(at: now) <= 0 }

    /// Ajoute (ou retire) du temps, sans descendre sous zéro.
    public mutating func adjust(by seconds: TimeInterval, at now: Date) {
        let value = max(0, remaining(at: now) + seconds)
        if isPaused {
            pausedRemaining = value
        } else {
            endDate = now.addingTimeInterval(value)
        }
        startDate = min(startDate, now)
    }

    public mutating func pause(at now: Date) {
        guard !isPaused else { return }
        pausedRemaining = remaining(at: now)
    }

    public mutating func resume(at now: Date) {
        guard let left = pausedRemaining else { return }
        let elapsed = max(0, endDate.timeIntervalSince(startDate) - left)
        endDate = now.addingTimeInterval(left)
        startDate = now.addingTimeInterval(-elapsed)
        pausedRemaining = nil
    }
}

public func formatDuration(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.up))
    let rest = total % 60
    return "\(total / 60):\(rest < 10 ? "0" : "")\(rest)"
}
