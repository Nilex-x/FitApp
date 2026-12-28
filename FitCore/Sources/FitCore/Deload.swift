import Foundation

/// Décharge : une semaine avec deux fois moins de séries, mêmes charges.
public enum Deload {
    public static let weeksBetween = 5
    public static let duration: TimeInterval = 7 * 86_400

    public static func isActive(start: Date?, now: Date) -> Bool {
        guard let start else { return false }
        return now >= start && now < start.addingTimeInterval(duration)
    }

    /// Proposée 5 semaines après la première séance ou la fin de la dernière décharge.
    public static func isDue(firstSession: Date?, lastStart: Date?, snoozedUntil: Date?, now: Date) -> Bool {
        guard let firstSession, !isActive(start: lastStart, now: now) else { return false }
        if let snoozedUntil, now < snoozedUntil { return false }
        let reference = max(firstSession, lastStart?.addingTimeInterval(duration) ?? firstSession)
        return now.timeIntervalSince(reference) >= Double(weeksBetween * 7) * 86_400
    }

    public static func sets(for planned: Int) -> Int { max(1, (planned + 1) / 2) }
}
