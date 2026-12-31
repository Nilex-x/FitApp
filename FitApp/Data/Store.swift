import FitCore
import Foundation
import SwiftData

@MainActor
enum Store {
    /// `url` sert aux tests qui écrivent sur disque.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: SchemaV9.self),
            migrationPlan: MigrationPlan.self,
            configurations: url.map { ModelConfiguration(url: $0) }
                ?? ModelConfiguration(isStoredInMemoryOnly: inMemory)
        )
    }

    /// Précharge le programme PPL, uniquement sur une base vide.
    static func seedIfNeeded(_ context: ModelContext) throws {
        try seedFoodsIfNeeded(context)
        guard try context.fetchCount(FetchDescriptor<Exercise>()) == 0 else { return try ensureProgram(context) }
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
        try ensureProgram(context)
    }

    /// Dernière fois qu'un exercice a été fait, hors décharge. Séries de travail seulement.
    struct Performance: Equatable {
        var sets: [PerformedSet] = []
        /// Objectif de ce jour-là : séries prévues (nil si inconnu) et fourchette.
        var plannedSets: Int?
        var repMin: Int?
        var repMax: Int?
        var date: Date?
    }

    /// Requête ciblée : seule la séance cherchée est chargée, quelle que soit la taille du carnet.
    static func lastPerformance(of exercise: Exercise) -> Performance {
        guard let context = exercise.modelContext else { return Performance() }
        let key = exercise.key
        var descriptor = FetchDescriptor<SessionExercise>(
            predicate: #Predicate {
                $0.exercise?.key == key && $0.session?.endedAt != nil && $0.session?.isDeload == false
                    && $0.sets.contains { $0.completedAt != nil && $0.isWarmup == false }
            },
            sortBy: [SortDescriptor(\.session?.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        let last = try? context.fetch(descriptor).first
        return Performance(sets: last?.reference ?? [], plannedSets: last?.plannedSets, repMin: last?.repMin,
                           repMax: last?.repMax, date: last?.session?.startedAt)
    }

    /// Les séries qu'une séance aura : nombre prévu, puis leur type.
    static func plannedKinds(_ item: TemplateExercise, week: CycleWeek, deload: Bool) -> (count: Int, kinds: [SetKind]) {
        let planned = week.setCount(item.sets)
        let count = deload ? Deload.sets(for: planned) : planned
        let kind = item.kind.flatMap(SetKind.init) ?? .normal
        // Pas de technique d'intensification pendant une décharge.
        let kinds = deload && !kind.countsForProgression
            ? Array(repeating: SetKind.normal, count: count) : SetKind.plan(kind, sets: count)
        return (count, kinds)
    }

    static func startSession(
        from template: WorkoutTemplate, deload: Bool, in context: ModelContext, now: Date = .now
    ) -> WorkoutSession {
        let session = WorkoutSession(startedAt: now, name: template.name, isDeload: deload)
        context.insert(session)
        if template.uid == nil { template.uid = UUID() }
        session.templateID = template.uid
        let cycle = template.program?.currentWeek(now: now)
        session.cycleWeek = cycle.map { $0.index + 1 }
        let week = cycle?.week ?? CycleWeek()
        for item in template.ordered {
            guard let exercise = item.exercise else { continue }
            let (low, high) = week.repRange(item.repMin, item.repMax)
            let entry = SessionExercise(
                position: item.position, supersetGroup: item.supersetGroup,
                repMin: low, repMax: high, restSeconds: item.restSeconds
            )
            context.insert(entry)
            entry.exercise = exercise
            entry.session = session
            // La décharge remplace la semaine de cycle pour la charge.
            entry.cycleLoad = deload ? 0 : week.load
            let (count, kinds) = plannedKinds(item, week: week, deload: deload)
            entry.plannedSets = count
            let values = Progression.prefill(
                previous: lastPerformance(of: exercise).sets, count: count, repMin: low
            )
            let load = CycleWeek(load: entry.cycleLoad)
            for (index, kind) in kinds.enumerated() {
                let value = values[min(index, values.count - 1)]
                var weight = value.weight.map { load.apply(to: $0, step: exercise.increment) }
                // Un dropset part d'environ 80 % de la dernière série.
                if kind == .dropset {
                    weight = weight.map { CycleWeek(load: -20).apply(to: $0, step: exercise.increment) }
                }
                let set = SetEntry(position: index, weight: weight, reps: value.reps)
                context.insert(set)
                set.kind = kind == .normal ? nil : kind.rawValue
                set.sessionExercise = entry
            }
        }
        context.saveReporting()
        return session
    }

    /// Conseil pour la prochaine fois. Une performance passée est jugée sur l'objectif
    /// de ce jour-là, même si le programme a changé depuis. La fourchette actuelle
    /// ne sert qu'à dire à combien de reps repartir.
    static func recommendation(
        for exercise: Exercise?, repMin: Int, repMax: Int, plannedSets: Int, performed: Performance
    ) -> Recommendation {
        let strategy = exercise?.strategy ?? .double
        var result = Progression.recommend(
            strategy: strategy, sets: performed.sets, plannedSets: performed.plannedSets ?? plannedSets,
            repMax: performed.repMax ?? repMax, repMin: performed.repMin ?? repMin,
            increment: exercise?.increment ?? 2.5
        )
        if case .increase(let weight, _) = result.advice { result.advice = .increase(weight: weight, reps: repMin) }
        return result
    }

    static func recommendation(for entry: SessionExercise, performed: Performance) -> Recommendation {
        recommendation(for: entry.exercise, repMin: entry.repMin, repMax: entry.repMax,
                       plannedSets: entry.plannedSets ?? entry.workSets.count, performed: performed)
            .adjusted(load: entry.cycleLoad, step: entry.exercise?.increment ?? 2.5)
    }

    static func advice(for entry: SessionExercise, performed: Performance) -> LoadAdvice {
        recommendation(for: entry, performed: performed).advice
    }

    /// Applique une charge aux séries de travail qui restent à faire.
    static func apply(weight: Double, reps: Int? = nil, to entry: SessionExercise, in context: ModelContext) {
        for set in entry.workSets where set.completedAt == nil && set.setKind.countsForProgression {
            set.weight = weight
            if let reps { set.reps = reps }
        }
        context.saveReporting()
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
