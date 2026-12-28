import FitCore
import Foundation

enum SetEffort: String, CaseIterable {
    case easy = "Facile", medium = "Modéré", hard = "Difficile"
}

extension SessionExercise {
    var workSets: [SetEntry] { ordered.filter { !$0.isWarmup } }
}

extension Exercise {
    var strategy: ProgressionStrategy { progression.flatMap(ProgressionStrategy.init) ?? .double }
}

extension SetEntry {
    var setKind: SetKind { kind.flatMap(SetKind.init) ?? .normal }

    var title: String { isWarmup ? "Échauffement" : "Série \(position + 1)" }

    var effortDescription: String {
        [difficulty, rir.map { "RIR \($0)" }, muscleFailure == true ? "Échec musculaire" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

extension WorkoutSession {
    /// Un tour de superset enchaîne les exercices de même rang, même après remplacement.
    var rounds: [[SetEntry]] {
        var result: [[SetEntry]] = []
        var entries = ordered[...]
        while let first = entries.popFirst() {
            var sets = first.sets
            if let group = first.supersetGroup {
                while let next = entries.first, next.supersetGroup == group {
                    sets += next.sets
                    entries.removeFirst()
                }
            }
            for position in Set(sets.map(\.position)).sorted() {
                result.append(sets.filter { $0.position == position })
            }
        }
        return result
    }

    var nextSet: SetEntry? {
        rounds.joined().first { $0.completedAt == nil }
    }

    func needsRest(after set: SetEntry) -> Bool {
        guard nextSet != nil, let round = rounds.first(where: { $0.contains { $0 === set } }) else { return false }
        return round.allSatisfy { $0.completedAt != nil }
    }
}
