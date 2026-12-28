import Foundation

/// Les faits de la semaine, calculés par le code. Le modèle ne fait que les reformuler.
public struct WeeklyReport: Equatable, Sendable {
    public var sessions: Int
    public var sets: Int
    public var muscleSets: [String: Double]
    /// Ressentis des séances : facile, correct, dur.
    public var feelings: [String]
    public var weightChange: Double?
    /// Objectifs réglés par muscle.
    public var goals: [String: Goal]

    public init(sessions: Int, sets: Int, muscleSets: [String: Double], feelings: [String], weightChange: Double?,
                goals: [String: Goal] = Goal.resolved([:])) {
        self.goals = goals
        self.sessions = sessions
        self.sets = sets
        self.muscleSets = muscleSets
        self.feelings = feelings
        self.weightChange = weightChange
    }

    private func muscles(_ matches: (Goal, Double) -> Bool) -> String {
        let names = goals.keys.sorted().filter { matches(goals[$0]!, muscleSets[$0] ?? 0) }
        return names.isEmpty ? "aucun" : names.joined(separator: ", ")
    }

    public var lines: [String] {
        var result = [
            "Séances terminées : \(sessions)",
            "Séries faites : \(sets)",
            "Muscles sous leur objectif hebdomadaire : \(muscles { $1 < $0.minimum })",
            "Muscles dans leur objectif : \(muscles { $1 >= $0.minimum && $1 <= $0.maximum })",
            "Muscles au-dessus de leur objectif : \(muscles { $1 > $0.maximum })",
        ]
        if !feelings.isEmpty {
            let counts = ["facile", "correct", "dur"].compactMap { feeling in
                let count = feelings.filter { $0 == feeling }.count
                return count > 0 ? "\(feeling) \(count) fois" : nil
            }
            result.append("Ressenti : \(counts.joined(separator: ", "))")
        }
        if let weightChange {
            let trend = WeightTrend.target.contains(weightChange) ? "dans l'objectif"
                : weightChange < WeightTrend.target.lowerBound ? "sous l'objectif" : "au-dessus de l'objectif"
            let value = weightChange.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
            result.append("Poids : \(weightChange >= 0 ? "+" : "")\(value) kg par semaine, \(trend)")
        }
        return result
    }
}
