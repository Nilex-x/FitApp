import Foundation

/// Type d'une série de travail, et la règle que les statistiques lui appliquent.
/// Toutes comptent pour une série dans le volume musculaire ; l'échauffement, à part, ne compte nulle part.
public enum SetKind: String, CaseIterable, Sendable {
    case normal, amrap, dropset, restPause, isometric, unilateral

    public var label: String {
        switch self {
        case .normal: "Normale"
        case .amrap: "AMRAP"
        case .dropset: "Dropset"
        case .restPause: "Rest-pause"
        case .isometric: "Isométrie"
        case .unilateral: "Unilatéral"
        }
    }

    public var rule: String {
        switch self {
        case .normal: "Compte dans le volume, le tonnage, la progression et les records."
        case .amrap: "Autant de reps que possible. Compte comme une série normale."
        case .dropset: "Charge réduite sans repos. Compte dans le volume et le tonnage, pas dans la progression ni les records."
        case .restPause: "Courtes pauses dans la série. Compte dans le volume et le tonnage, pas dans la progression ni les records."
        case .isometric: "Les reps sont des secondes. Compte dans le volume et la progression, pas dans le tonnage ni les records."
        case .unilateral: "Charge et reps par côté. Le tonnage compte les deux côtés."
        }
    }

    public var countsForProgression: Bool { self != .dropset && self != .restPause }
    public var countsForRecords: Bool { self == .normal || self == .amrap || self == .unilateral }
    public var tonnageFactor: Double {
        switch self {
        case .isometric: 0
        case .unilateral: 2
        default: 1
        }
    }

    /// Une technique d'intensification s'ajoute après les séries prévues ;
    /// AMRAP remplace la dernière ; les autres s'appliquent à toutes.
    public static func plan(_ kind: SetKind, sets: Int) -> [SetKind] {
        switch kind {
        case .dropset, .restPause: Array(repeating: .normal, count: sets) + [kind]
        case .amrap: Array(repeating: .normal, count: max(0, sets - 1)) + [.amrap]
        case .normal, .isometric, .unilateral: Array(repeating: kind, count: sets)
        }
    }
}

public extension PerformedSet {
    var tonnage: Double { (weight ?? 0) * Double(reps) * kind.tonnageFactor }
    /// Reps comparables entre elles : une durée d'isométrie n'en est pas.
    var countedReps: Int { kind == .isometric ? 0 : reps }
}

/// Ce qu'une semaine de cycle ajoute au programme.
public struct CycleWeek: Codable, Equatable, Sendable {
    public var sets: Int
    public var reps: Int
    /// Pourcentage de charge par rapport à la charge de référence.
    public var load: Double

    public init(sets: Int = 0, reps: Int = 0, load: Double = 0) {
        self.sets = sets
        self.reps = reps
        self.load = load
    }

    public var isNeutral: Bool { sets == 0 && reps == 0 && load == 0 }

    public var summary: String {
        var parts: [String] = []
        if sets != 0 { parts.append("\(sets > 0 ? "+" : "")\(sets) série\(abs(sets) > 1 ? "s" : "")") }
        if reps != 0 { parts.append("\(reps > 0 ? "+" : "")\(reps) reps") }
        if load != 0 { parts.append("\(load > 0 ? "+" : "")\(load.formatted(.number.precision(.fractionLength(0...1)))) % de charge") }
        return parts.isEmpty ? "réglages de base" : parts.joined(separator: ", ")
    }

    public func setCount(_ base: Int) -> Int { max(1, base + sets) }
    public func repRange(_ low: Int, _ high: Int) -> (Int, Int) { (max(1, low + reps), max(1, high + reps)) }

    /// La charge de la semaine à partir de la charge de référence, au palier près.
    public func apply(to reference: Double, step: Double) -> Double {
        Self.rounded(reference * (1 + load / 100), step: step, unchanged: load == 0, or: reference)
    }

    /// L'inverse : retrouve la charge de référence d'une séance faite pendant cette semaine,
    /// pour que les pourcentages ne se cumulent pas d'une semaine à l'autre.
    public static func reference(of weight: Double, load: Double, step: Double) -> Double {
        rounded(weight / (1 + load / 100), step: step, unchanged: load == 0, or: weight)
    }

    private static func rounded(_ value: Double, step: Double, unchanged: Bool, or original: Double) -> Double {
        if unchanged { return original }
        return step > 0 ? max(0, (value / step).rounded() * step) : value
    }

    /// Rang (à partir de 0) de la semaine en cours dans un cycle de `length` semaines.
    public static func index(start: Date, now: Date, length: Int, calendar: Calendar = .isoWeek) -> Int {
        guard length > 1 else { return 0 }
        let first = calendar.dateInterval(of: .weekOfYear, for: start)!.start
        let current = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        let weeks = calendar.dateComponents([.weekOfYear], from: first, to: current).weekOfYear ?? 0
        return ((weeks % length) + length) % length
    }
}
