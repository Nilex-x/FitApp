/// Une série réalisée. `weight` est nil pour le poids du corps ou l'élastique.
public struct PerformedSet: Equatable, Sendable {
    public var weight: Double?
    public var reps: Int
    public var muscleFailure: Bool
    public init(weight: Double?, reps: Int, muscleFailure: Bool = false) {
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

/// Double progression.
public enum Progression {
    public static let targetRIR = 1...3

    /// La charge de référence est la plus lourde de la séance. On monte seulement si
    /// toutes les séries prévues ont été faites à cette charge, en haut de la fourchette.
    public static func advice(
        sets: [PerformedSet], plannedSets: Int, repMax: Int, repMin: Int, increment: Double
    ) -> LoadAdvice {
        guard let top = sets.compactMap(\.weight).max() else { return .keep(weight: nil) }
        guard !sets.contains(where: \.muscleFailure) else { return .keep(weight: top) }
        let successful = sets.filter { $0.weight == top && $0.reps >= repMax }
        guard plannedSets > 0, successful.count >= plannedSets else { return .keep(weight: top) }
        return .increase(weight: top + increment, reps: repMin)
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
