import FitCore
import Foundation
import SwiftData

/// Modifications d'une séance en cours. Le programme enregistré n'est jamais touché,
/// et une série déjà validée n'est jamais supprimée.
extension WorkoutSession {
    /// Un superset se déplace d'un seul bloc.
    var blocks: [[SessionExercise]] {
        var result: [[SessionExercise]] = []
        for entry in ordered {
            if let group = entry.supersetGroup, result.last?.last?.supersetGroup == group {
                result[result.count - 1].append(entry)
            } else {
                result.append([entry])
            }
        }
        return result
    }

    var lastCompletedSet: SetEntry? {
        exercises.flatMap(\.sets)
            .filter { $0.completedAt != nil }
            .max { $0.completedAt! < $1.completedAt! }
    }
}

extension Store {
    static func moveBlocks(of session: WorkoutSession, from offsets: IndexSet, to destination: Int,
                           in context: ModelContext) {
        var blocks = session.blocks
        let moved = offsets.map { blocks[$0] }
        for index in offsets.reversed() { blocks.remove(at: index) }
        blocks.insert(contentsOf: moved, at: destination - offsets.count { $0 < destination })
        renumber(blocks.flatMap { $0 })
        context.saveReporting()
    }

    /// Reporte l'exercice (avec son superset) en fin de séance.
    static func postpone(_ entry: SessionExercise, in context: ModelContext) {
        guard let session = entry.session,
              let index = session.blocks.firstIndex(where: { $0.contains { $0 === entry } }) else { return }
        moveBlocks(of: session, from: [index], to: session.blocks.count, in: context)
    }

    /// Reporter n'a de sens que s'il reste autre chose à faire après.
    static func canPostpone(_ entry: SessionExercise) -> Bool {
        guard let blocks = entry.session?.blocks,
              let index = blocks.firstIndex(where: { $0.contains { $0 === entry } }) else { return false }
        return blocks.dropFirst(index + 1).joined().contains { $0.sets.contains { $0.completedAt == nil } }
    }

    static func addSet(to entry: SessionExercise, in context: ModelContext) {
        let last = entry.ordered.last
        // Les échauffements ont des rangs négatifs : une série de travail ne part jamais d'eux.
        let set = SetEntry(position: (entry.workSets.last?.position ?? -1) + 1, weight: last?.weight,
                           reps: last?.reps ?? entry.repMin)
        context.insert(set)
        // Isométrie et unilatéral se prolongent ; un dropset ne se répète pas tout seul.
        if let kind = entry.workSets.last?.setKind, kind == .isometric || kind == .unilateral { set.kind = kind.rawValue }
        set.sessionExercise = entry
        context.saveReporting()
    }

    static func setKind(_ kind: SetKind, of set: SetEntry, in context: ModelContext) {
        guard !set.isWarmup else { return }
        set.kind = kind == .normal ? nil : kind.rawValue
        context.saveReporting()
    }

    /// La série non faite qui précède, avec laquelle on peut échanger.
    static func previousPending(of set: SetEntry) -> SetEntry? {
        set.sessionExercise?.ordered.last {
            $0.position < set.position && $0.completedAt == nil && $0.isWarmup == set.isWarmup
        }
    }

    /// Fait passer une série non faite avant la précédente. Les rangs sont échangés,
    /// donc les tours de superset ne bougent pas.
    static func advanceSet(_ set: SetEntry, in context: ModelContext) {
        guard set.completedAt == nil, let other = previousPending(of: set) else { return }
        (set.position, other.position) = (other.position, set.position)
        context.saveReporting()
    }

    /// La dernière série d'un exercice ne se retire qu'avec l'exercice, choix explicite.
    static func canRemoveSet(of entry: SessionExercise) -> Bool {
        entry.workSets.count > 1 && entry.workSets.contains { $0.completedAt == nil }
    }

    /// Retire la dernière série non faite. Le nombre de séries prévues ne baisse pas :
    /// en faire moins ne doit pas déclencher une hausse de charge.
    static func removeLastSet(of entry: SessionExercise, in context: ModelContext) {
        guard canRemoveSet(of: entry), let set = entry.workSets.last(where: { $0.completedAt == nil }) else { return }
        remove([set], from: entry, in: context)
    }

    /// Les échauffements ont des rangs négatifs : ils passent avant les séries de travail
    /// sans les renuméroter, donc les tours de superset ne bougent pas.
    static func addWarmup(to entry: SessionExercise, in context: ModelContext) {
        let previous = entry.ordered.last { $0.isWarmup }
        let reference = previous ?? entry.workSets.first
        for set in entry.sets where set.isWarmup { set.position -= 1 }
        // Sans échauffement précédent, on part d'environ la moitié de la charge de travail.
        let weight = previous?.weight ?? reference?.weight.map { half($0, step: entry.exercise?.increment ?? 2.5) }
        let set = SetEntry(position: -1, weight: weight, reps: previous?.reps ?? reference?.reps ?? entry.repMin)
        context.insert(set)
        set.isWarmup = true
        set.sessionExercise = entry
        context.saveReporting()
    }

    /// Montée en charge avant la première série : part de la charge de travail et répétitions.
    private static let ramp: [(part: Double, reps: Int)] = [(0.4, 8), (0.6, 5), (0.8, 3)]

    /// Sans charge connue il n'y a rien à calculer, et un échauffement commencé ne se refait pas.
    static func canRampUp(_ entry: SessionExercise) -> Bool {
        (entry.workSets.first?.weight ?? 0) > 0 && !entry.sets.contains { $0.completedAt != nil }
    }

    /// Remplace les échauffements par la montée. Les charges sont arrondies au palier inférieur,
    /// jamais sous la barre à vide ; les paliers qui se confondent ne sont faits qu'une fois.
    static func rampUp(_ entry: SessionExercise, in context: ModelContext) {
        guard canRampUp(entry), let top = entry.workSets.first?.weight else { return }
        let step = entry.exercise?.increment ?? 2.5
        let lowest = entry.exercise?.equipment == "Barre" ? 20 : step
        var steps: [(weight: Double, reps: Int)] = []
        for (part, reps) in ramp {
            let raw = top * part
            let weight = max(lowest, step > 0 ? (raw / step + 1e-9).rounded(.down) * step : raw)
            if weight < top, weight != steps.last?.weight { steps.append((weight, reps)) }
        }
        guard !steps.isEmpty else { return }
        for set in entry.sets where set.isWarmup {
            set.sessionExercise = nil
            context.delete(set)
        }
        for (index, step) in steps.enumerated() {
            let set = SetEntry(position: index - steps.count, weight: step.weight, reps: step.reps)
            context.insert(set)
            set.isWarmup = true
            set.sessionExercise = entry
        }
        context.saveReporting()
    }

    static func removeWarmup(of entry: SessionExercise, in context: ModelContext) {
        guard let set = entry.ordered.last(where: { $0.isWarmup && $0.completedAt == nil }) else { return }
        remove([set], from: entry, in: context)
    }

    /// Au moins un incrément, sans dépasser la charge de travail.
    private static func half(_ weight: Double, step: Double) -> Double {
        step > 0 ? min(weight, max(step, (weight / 2 / step).rounded(.down) * step)) : weight / 2
    }

    /// Retire ce qui reste à faire ; l'exercice disparaît si rien n'a été fait.
    static func removeRemaining(of entry: SessionExercise, in context: ModelContext) {
        remove(entry.sets.filter { $0.completedAt == nil }, from: entry, in: context)
    }

    private static func remove(_ sets: [SetEntry], from entry: SessionExercise, in context: ModelContext) {
        let session = entry.session
        let empties = sets.count == entry.sets.count
        // Les autres séries gardent leur rang : c'est lui qui forme les tours de superset.
        for set in sets {
            set.sessionExercise = nil
            context.delete(set)
        }
        if empties {
            entry.session = nil
            context.delete(entry)
            if let rest = session?.ordered {
                for (other, group) in zip(rest, Superset.normalize(rest.map(\.supersetGroup))) {
                    other.supersetGroup = group
                }
                renumber(rest)
            }
        }
        context.saveReporting()
    }

    /// Exercice improvisé, ajouté à la fin de cette séance seulement.
    static func addExercise(_ exercise: Exercise, to session: WorkoutSession, in context: ModelContext) {
        let entry = SessionExercise(position: (session.exercises.map(\.position).max() ?? -1) + 1,
                                    supersetGroup: nil, repMin: 9, repMax: 12, restSeconds: 90)
        context.insert(entry)
        entry.exercise = exercise
        entry.session = session
        let count = session.isDeload ? Deload.sets(for: 3) : 3
        entry.plannedSets = count
        let values = Progression.prefill(previous: lastPerformance(of: exercise).sets, count: count, repMin: 9)
        for (position, value) in values.enumerated() {
            let set = SetEntry(position: position, weight: value.weight, reps: value.reps)
            context.insert(set)
            set.sessionExercise = entry
        }
        context.saveReporting()
    }

    private static func renumber(_ entries: [SessionExercise]) {
        for (position, entry) in entries.enumerated() { entry.position = position }
    }
}
