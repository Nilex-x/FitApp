/// Une série réalisée. `weight` est nil pour le poids du corps ou l'élastique.
public struct PerformedSet: Equatable, Sendable {
    public var weight: Double?
    public var reps: Int
    public var muscleFailure: Bool
    /// Répétitions en réserve, si elles ont été notées. N'entre dans aucune règle.
    public var rir: Int?
    public var kind: SetKind
    public init(weight: Double?, reps: Int, muscleFailure: Bool = false, rir: Int? = nil, kind: SetKind = .normal) {
        self.rir = rir
        self.kind = kind
        self.muscleFailure = muscleFailure
        self.weight = weight
        self.reps = reps
    }
}

public enum LoadAdvice: Equatable, Sendable {
    /// Monter la charge et repartir au bas de la fourchette.
    case increase(weight: Double, reps: Int)
    /// Garder la charge.
    case keep(weight: Double?)
}

public enum ProgressionStrategy: String, CaseIterable, Sendable {
    case double, linear, manual

    public var label: String {
        switch self {
        case .double: "Double progression"
        case .linear: "Linéaire"
        case .manual: "Manuelle"
        }
    }

    public var rule: String {
        switch self {
        case .double: "La charge monte quand toutes les séries prévues atteignent le haut de la fourchette."
        case .linear: "La charge monte quand toutes les séries prévues atteignent le bas de la fourchette."
        case .manual: "Aucune hausse proposée : tu choisis tes charges."
        }
    }
}

/// Un conseil de charge et ce qui l'explique.
public struct Recommendation: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case noWeight, failure, manual
        /// `successful` séries sur `planned` ont atteint `reps` à la charge la plus lourde.
        case incomplete(successful: Int, planned: Int, reps: Int)
        case reached(planned: Int, reps: Int)
    }

    public var advice: LoadAdvice
    public var strategy: ProgressionStrategy
    public var reason: Reason

    public var explanation: String {
        switch reason {
        case .noWeight: "Aucune charge notée la dernière fois."
        case .failure: "Un échec musculaire a été noté : pas de hausse."
        case .manual: strategy.rule
        case .incomplete(let successful, let planned, let reps):
            "\(successful) sur \(planned) séries prévues à \(reps) reps ou plus avec la charge la plus lourde."
        case .reached(let planned, let reps):
            "Les \(planned) séries prévues ont atteint \(reps) reps avec la charge la plus lourde."
        }
    }
}

public enum Progression {
    public static let targetRIR = 1...3

    /// La charge de référence est la plus lourde de la séance. On monte seulement si
    /// toutes les séries prévues ont été faites à cette charge, au nombre de reps visé.
    public static func recommend(
        strategy: ProgressionStrategy = .double,
        sets: [PerformedSet], plannedSets: Int, repMax: Int, repMin: Int, increment: Double
    ) -> Recommendation {
        // Dropsets et rest-pause n'entrent pas dans le jugement.
        let sets = sets.filter(\.kind.countsForProgression)
        func result(_ advice: LoadAdvice, _ reason: Recommendation.Reason) -> Recommendation {
            Recommendation(advice: advice, strategy: strategy, reason: reason)
        }
        guard let top = sets.compactMap(\.weight).max() else { return result(.keep(weight: nil), .noWeight) }
        guard strategy != .manual else { return result(.keep(weight: top), .manual) }
        guard !sets.contains(where: \.muscleFailure) else { return result(.keep(weight: top), .failure) }
        let target = strategy == .linear ? repMin : repMax
        let successful = sets.count { $0.weight == top && $0.reps >= target }
        guard plannedSets > 0, successful >= plannedSets else {
            return result(.keep(weight: top), .incomplete(successful: successful, planned: plannedSets, reps: target))
        }
        return result(.increase(weight: top + increment, reps: repMin), .reached(planned: plannedSets, reps: target))
    }

    public static func advice(
        sets: [PerformedSet], plannedSets: Int, repMax: Int, repMin: Int, increment: Double
    ) -> LoadAdvice {
        recommend(sets: sets, plannedSets: plannedSets, repMax: repMax, repMin: repMin, increment: increment).advice
    }

    /// Valeurs préremplies : la série de même rang de la dernière séance,
    /// sinon sa dernière série, sinon le bas de la fourchette sans charge.
    public static func prefill(previous: [PerformedSet], count: Int, repMin: Int) -> [PerformedSet] {
        (0..<max(count, 0)).map { index in
            if index < previous.count { return previous[index] }
            return previous.last ?? PerformedSet(weight: nil, reps: repMin)
        }
    }
}
