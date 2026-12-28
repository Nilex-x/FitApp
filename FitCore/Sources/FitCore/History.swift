import Foundation

/// Une séance passée d'un exercice. Les séries sont les séries de travail faites.
public struct ExerciseSession: Equatable, Sendable {
    public var date: Date
    public var name: String
    public var isDeload: Bool
    public var sets: [PerformedSet]

    public init(date: Date, name: String, isDeload: Bool, sets: [PerformedSet]) {
        self.date = date
        self.name = name
        self.isDeload = isDeload
        self.sets = sets
    }

    /// Les séries comparables d'une séance à l'autre.
    public var recordSets: [PerformedSet] { sets.filter(\.kind.countsForRecords) }
    public var topWeight: Double? { recordSets.compactMap(\.weight).max() }
    public var totalReps: Int { sets.reduce(0) { $0 + $1.countedReps } }
    public var volume: Double { sets.reduce(0) { $0 + $1.tonnage } }
    /// 1RM estimé (formule d'Epley), sur la meilleure série.
    public var estimatedMax: Double? {
        recordSets.filter { $0.reps > 0 }.compactMap { set in set.weight.map { $0 * (1 + Double(set.reps) / 30) } }.max()
    }
}

/// Un record avec sa date et son contexte. À égalité, la première fois compte.
public struct PersonalRecord: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable { case weight, reps, volume }

    public var kind: Kind
    /// Série du record. Nil pour le volume, qui porte sur toute la séance.
    public var set: PerformedSet?
    public var session: ExerciseSession

    public static func all(in sessions: [ExerciseSession]) -> [PersonalRecord] {
        let ordered = sessions.sorted { $0.date < $1.date }
        var best: [Kind: (score: (Double, Double), record: PersonalRecord)] = [:]
        func offer(_ kind: Kind, _ score: (Double, Double), _ set: PerformedSet?, _ session: ExerciseSession) {
            if let current = best[kind], current.score >= score { return }
            best[kind] = (score, PersonalRecord(kind: kind, set: set, session: session))
        }
        for session in ordered {
            for set in session.recordSets where set.reps > 0 {
                if let weight = set.weight { offer(.weight, (weight, Double(set.reps)), set, session) }
                offer(.reps, (Double(set.reps), set.weight ?? 0), set, session)
            }
            if session.volume > 0 { offer(.volume, (session.volume, 0), nil, session) }
        }
        return Kind.allCases.compactMap { best[$0]?.record }
    }
}

/// Compare le meilleur des 3 dernières séances au meilleur des 3 précédentes.
public enum Trend: Equatable, Sendable {
    case stagnation
    /// Baisse en pourcentage.
    case decline(Int)

    public static let window = 3

    /// Hors décharges. Mesure le 1RM estimé, ou les reps sans charge. Il faut au moins 4 séances.
    public static func detect(_ sessions: [ExerciseSession]) -> Trend? {
        let ordered = sessions.filter { !$0.isDeload && !$0.sets.isEmpty }.sorted { $0.date < $1.date }
        let weighted = ordered.last?.topWeight != nil
        let values = ordered.compactMap { session -> Double? in
            weighted ? session.estimatedMax : session.recordSets.map { Double($0.reps) }.max()
        }
        guard values.count > window,
              let recent = values.suffix(window).max(),
              let reference = values.dropLast(window).suffix(window).max(), reference > 0 else { return nil }
        let change = recent / reference - 1
        if change < -0.025 { return .decline(Int((-change * 100).rounded())) }
        return change <= 0.005 ? .stagnation : nil
    }

    public var message: String {
        switch self {
        case .stagnation: "Stagnation sur les 3 dernières séances"
        case .decline(let percent): "En baisse de \(percent) % sur les 3 dernières séances"
        }
    }
}
