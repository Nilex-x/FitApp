import FitCore
import Foundation
import SwiftData

@MainActor
enum Store {
    /// `url` sert aux tests qui écrivent sur disque.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self),
            migrationPlan: MigrationPlan.self,
            configurations: url.map { ModelConfiguration(url: $0) }
                ?? ModelConfiguration(isStoredInMemoryOnly: inMemory)
        )
    }

    /// Précharge le programme PPL, uniquement sur une base vide.
    static func seedIfNeeded(_ context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<Exercise>()) == 0 else { return }
        for (position, workout) in SeedProgram.workouts.enumerated() {
            let template = WorkoutTemplate(name: workout.name, weekdays: workout.weekdays, position: position)
            context.insert(template)
            for (index, seed) in workout.exercises.enumerated() {
                let exercise = Exercise(
                    key: seed.key, name: seed.name, muscles: seed.muscles,
                    equipment: seed.equipment, increment: seed.increment
                )
                context.insert(exercise)
                let item = TemplateExercise(
                    position: index, sets: seed.sets, repMin: seed.repMin, repMax: seed.repMax,
                    restSeconds: seed.rest, supersetGroup: seed.supersetGroup
                )
                context.insert(item)
                item.exercise = exercise
                item.template = template
            }
        }
        try context.save()
    }

    /// Dernière fois qu'un exercice a été fait, hors décharge.
    struct Performance: Equatable {
        var sets: [PerformedSet] = []
        /// Objectif de ce jour-là : séries prévues (nil si inconnu) et haut de la fourchette.
        var plannedSets: Int?
        var repMax: Int?
    }

    /// Requête ciblée : seule la séance cherchée est chargée, quelle que soit la taille du carnet.
    static func lastPerformance(of exercise: Exercise) -> Performance {
        guard let context = exercise.modelContext else { return Performance() }
        let key = exercise.key
        var descriptor = FetchDescriptor<SessionExercise>(
            predicate: #Predicate {
                $0.exercise?.key == key && $0.session?.endedAt != nil && $0.session?.isDeload == false
                    && $0.sets.contains { $0.completedAt != nil }
            },
            sortBy: [SortDescriptor(\.session?.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        let last = try? context.fetch(descriptor).first
        return Performance(sets: last?.done ?? [], plannedSets: last?.plannedSets, repMax: last?.repMax)
    }

    static func startSession(
        from template: WorkoutTemplate, deload: Bool, in context: ModelContext, now: Date = .now
    ) -> WorkoutSession {
        let session = WorkoutSession(startedAt: now, name: template.name, isDeload: deload)
        context.insert(session)
        for item in template.ordered {
            guard let exercise = item.exercise else { continue }
            let entry = SessionExercise(
                position: item.position, supersetGroup: item.supersetGroup,
                repMin: item.repMin, repMax: item.repMax, restSeconds: item.restSeconds
            )
            context.insert(entry)
            entry.exercise = exercise
            entry.session = session
            let count = deload ? Deload.sets(for: item.sets) : item.sets
            entry.plannedSets = count
            let values = Progression.prefill(
                previous: lastPerformance(of: exercise).sets, count: count, repMin: item.repMin
            )
            for (index, value) in values.enumerated() {
                let set = SetEntry(position: index, weight: value.weight, reps: value.reps)
                context.insert(set)
                set.sessionExercise = entry
            }
        }
        context.saveReporting()
        return session
    }

    /// Conseil pour la prochaine fois. Une performance passée est jugée sur l'objectif
    /// de ce jour-là, même si le programme a changé depuis.
    static func advice(for entry: SessionExercise, performed: Performance) -> LoadAdvice {
        Progression.advice(
            sets: performed.sets, plannedSets: performed.plannedSets ?? entry.plannedSets ?? entry.sets.count,
            repMax: performed.repMax ?? entry.repMax, repMin: entry.repMin, increment: entry.exercise?.increment ?? 2.5
        )
    }

    /// Retire les séries non faites. Une séance sans aucune série est supprimée.
    /// Renvoie false dans ce cas. Si l'enregistrement échoue, la séance reste ouverte et intacte :
    /// on peut rappeler la fonction pour réessayer.
    @discardableResult
    static func finish(
        _ session: WorkoutSession, in context: ModelContext, now: Date = .now,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> Bool {
        // Les séries saisies sont écrites d'abord : l'annulation ne doit porter que sur la clôture.
        try context.save()
        let kept = !session.ordered.allSatisfy { $0.done.isEmpty }
        if kept {
            for entry in session.exercises {
                for set in entry.sets where set.completedAt == nil { context.delete(set) }
            }
            session.endedAt = now
        } else {
            context.delete(session)
        }
        do {
            try save(context)
        } catch {
            // Sans ça, l'enregistrement automatique clôturerait la séance plus tard, sans Santé.
            context.rollback()
            throw error
        }
        return kept
    }
}
