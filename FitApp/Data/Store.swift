import FitCore
import Foundation
import SwiftData

@MainActor
enum Store {
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            migrationPlan: MigrationPlan.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory)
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

    /// Dernières séries validées pour un exercice, hors décharge.
    static func lastPerformance(of exercise: Exercise) -> [PerformedSet] {
        exercise.sessionUses
            .filter { $0.session?.endedAt != nil && $0.session?.isDeload == false && !$0.done.isEmpty }
            .max { $0.session!.startedAt < $1.session!.startedAt }?
            .done ?? []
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
            let values = Progression.prefill(
                previous: lastPerformance(of: exercise), count: count, repMin: item.repMin
            )
            for (index, value) in values.enumerated() {
                let set = SetEntry(position: index, weight: value.weight, reps: value.reps)
                context.insert(set)
                set.sessionExercise = entry
            }
        }
        try? context.save()
        return session
    }

    /// Conseil pour la prochaine fois, d'après les dernières séries validées.
    static func advice(for entry: SessionExercise, performed: [PerformedSet], plannedSets: Int) -> LoadAdvice {
        Progression.advice(
            sets: performed, plannedSets: plannedSets, repMax: entry.repMax,
            repMin: entry.repMin, increment: entry.exercise?.increment ?? 2.5
        )
    }

    /// Retire les séries non faites. Une séance sans aucune série est supprimée.
    /// Renvoie false dans ce cas.
    @discardableResult
    static func finish(_ session: WorkoutSession, in context: ModelContext, now: Date = .now) -> Bool {
        if session.ordered.allSatisfy({ $0.done.isEmpty }) {
            context.delete(session)
            try? context.save()
            return false
        }
        for entry in session.exercises {
            for set in entry.sets where set.completedAt == nil { context.delete(set) }
        }
        session.endedAt = now
        try? context.save()
        return true
    }
}
