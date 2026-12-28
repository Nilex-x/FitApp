import Foundation

/// Séries hebdomadaires par muscle : 1 pour le muscle principal, 0,5 pour les secondaires.
public enum Volume {
    public static let target = 10.0...20.0
    /// Muscles signalés quand ils sortent de la cible.
    public static let tracked = [
        "Pectoraux", "Dos", "Épaules", "Biceps", "Triceps", "Quadriceps",
        "Ischio-jambiers", "Fessiers", "Mollets", "Abdominaux",
    ]

    public enum Status: Equatable, Sendable { case below, inRange, above }

    /// `entries` : muscles d'un exercice (le principal en premier) et nombre de séries faites.
    public static func perMuscle(_ entries: [(muscles: [String], sets: Int)]) -> [String: Double] {
        var totals: [String: Double] = [:]
        for entry in entries where entry.sets > 0 {
            for (index, muscle) in entry.muscles.enumerated() {
                totals[muscle, default: 0] += Double(entry.sets) * (index == 0 ? 1 : 0.5)
            }
        }
        return totals
    }

    public static func status(_ sets: Double) -> Status {
        sets < target.lowerBound ? .below : sets > target.upperBound ? .above : .inRange
    }
}

public struct Records: Equatable, Sendable {
    public var maxWeight: Double?
    /// Meilleur nombre de reps à la charge maximale.
    public var repsAtMaxWeight: Int?
    /// 1RM estimé (formule d'Epley).
    public var estimatedMax: Double?
    public var bestSessionVolume: Double?
    public var maxReps: Int?

    public init(sessions: [[PerformedSet]]) {
        let all = sessions.flatMap { $0 }.filter { $0.reps > 0 && $0.kind.countsForRecords }
        maxReps = all.map(\.reps).max()
        maxWeight = all.compactMap(\.weight).max()
        repsAtMaxWeight = all.filter { $0.weight != nil && $0.weight == maxWeight }.map(\.reps).max()
        estimatedMax = all.compactMap { set in set.weight.map { $0 * (1 + Double(set.reps) / 30) } }.max()
        bestSessionVolume = sessions
            .map { $0.reduce(0) { $0 + $1.tonnage } }
            .filter { $0 > 0 }.max()
    }
}

/// Tendance du poids sur les 3 dernières semaines.
public enum WeightTrend {
    public static let target = 0.25...0.5
    public static let window: TimeInterval = 21 * 86_400
    public static let minimumSpan: TimeInterval = 14 * 86_400

    /// Pente en kg par semaine (moindres carrés). Nil sans au moins 3 pesées sur 14 jours.
    public static func weeklyChange(_ points: [(date: Date, kg: Double)], now: Date) -> Double? {
        let recent = points.filter { $0.date <= now && now.timeIntervalSince($0.date) <= window }
        guard recent.count >= 3,
              let first = recent.map(\.date).min(), let last = recent.map(\.date).max(),
              last.timeIntervalSince(first) >= minimumSpan else { return nil }
        let xs = recent.map { $0.date.timeIntervalSince(first) / (7 * 86_400) }
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = recent.reduce(0) { $0 + $1.kg } / Double(recent.count)
        let top = zip(xs, recent).reduce(0) { $0 + ($1.0 - meanX) * ($1.1.kg - meanY) }
        let bottom = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        return top / bottom
    }
}
