import FitCore
import Foundation
import SwiftData

/// Planning daté, objectifs et lectures limitées à une période.
extension Store {
    static func goals(in context: ModelContext) -> [String: Goal] {
        let custom = (try? context.fetch(FetchDescriptor<MuscleGoal>())) ?? []
        return Goal.resolved(Dictionary(uniqueKeysWithValues: custom.map {
            ($0.muscle, Goal(minimum: $0.minimum, maximum: $0.maximum))
        }))
    }

    static func setGoal(_ muscle: String, _ goal: Goal, in context: ModelContext) throws {
        let found = try context.fetch(FetchDescriptor<MuscleGoal>(predicate: #Predicate { $0.muscle == muscle })).first
        if let found {
            found.minimum = goal.minimum
            found.maximum = goal.maximum
        } else {
            context.insert(MuscleGoal(muscle: muscle, minimum: goal.minimum, maximum: goal.maximum))
        }
    }

    static func resetGoals(in context: ModelContext) {
        for goal in (try? context.fetch(FetchDescriptor<MuscleGoal>())) ?? [] { context.delete(goal) }
        context.saveReporting()
    }

    static func plannedDay(_ day: Int, in context: ModelContext) throws -> PlannedDay? {
        try context.fetch(FetchDescriptor<PlannedDay>(predicate: #Predicate { $0.day == day })).first
    }

    static func setPlan(_ day: Int, workout: String?, in context: ModelContext) throws {
        if let found = try plannedDay(day, in: context) {
            found.workout = workout
        } else {
            context.insert(PlannedDay(day: day, workout: workout))
        }
    }

    /// Le programme que le planning hebdomadaire place ce jour-là.
    static func weeklyTemplate(on date: Date, _ templates: [WorkoutTemplate]) -> WorkoutTemplate? {
        let weekday = Calendar.current.component(.weekday, from: date)
        return templates.first { $0.weekdays.contains(weekday) }
    }

    /// Séance du jour : l'exception datée passe avant le planning hebdomadaire.
    static func template(on date: Date, _ templates: [WorkoutTemplate], days: [PlannedDay]) -> WorkoutTemplate? {
        let key = Calendar.isoWeek.dayKey(date)
        guard let day = days.first(where: { $0.day == key }) else { return weeklyTemplate(on: date, templates) }
        guard let name = day.workout else { return nil }
        // Programme renommé ou supprimé depuis : on revient au planning.
        return templates.first { $0.name == name } ?? weeklyTemplate(on: date, templates)
    }

    /// Fige les jours écoulés, pour qu'un changement de programme ne réécrive pas le passé.
    /// Rien n'est reconstitué avant la première ouverture.
    static func freezePlan(in context: ModelContext, now: Date = .now, defaults: UserDefaults = .standard) {
        let calendar = Calendar.isoWeek
        let today = calendar.startOfDay(for: now)
        let last = defaults.double(forKey: "planFrozenUntil")
        defer { defaults.set(today.timeIntervalSince1970, forKey: "planFrozenUntil") }
        guard last > 0, let templates = try? context.fetch(FetchDescriptor<WorkoutTemplate>(
            sortBy: [SortDescriptor(\.position)])).active else { return }
        // Au plus un an de rattrapage.
        var date = max(calendar.startOfDay(for: Date(timeIntervalSince1970: last)),
                       calendar.date(byAdding: .year, value: -1, to: today)!)
        while date < today {
            let key = calendar.dayKey(date)
            if (try? plannedDay(key, in: context)) == nil {
                context.insert(PlannedDay(day: key, workout: weeklyTemplate(on: date, templates)?.name))
            }
            date = calendar.date(byAdding: .day, value: 1, to: date)!
        }
        context.saveReporting()
    }

    /// Séances terminées d'une période, avec leurs séries.
    static func finishedSessions(since start: Date, before end: Date = .distantFuture,
                                 in context: ModelContext) -> [WorkoutSession] {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.startedAt >= start && $0.startedAt < end && $0.endedAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.relationshipKeyPathsForPrefetching = [\.exercises]
        return (try? context.fetch(descriptor)) ?? []
    }

    static func firstSessionDate(in context: ModelContext) -> Date? {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first?.startedAt
    }

    static func weekVolumes(_ weeks: Int, now: Date = .now, in context: ModelContext) -> [WeekVolume] {
        let calendar = Calendar.isoWeek
        let start = calendar.dateInterval(
            of: .weekOfYear, for: calendar.date(byAdding: .weekOfYear, value: 1 - weeks, to: now)!)!.start
        // Une seule lecture pour les séries, au lieu d'une par exercice de séance.
        var descriptor = FetchDescriptor<SessionExercise>(predicate: #Predicate {
            $0.session?.endedAt != nil && $0.session.flatMap { $0.startedAt >= start } == true
        })
        descriptor.relationshipKeyPathsForPrefetching = [\.sets, \.session, \.exercise]
        let entries = (try? context.fetch(descriptor)) ?? []
        let sessions = Dictionary(grouping: entries) { $0.session?.persistentModelID }.values.compactMap { group in
            group.first?.session.map { session in
                WeekVolume.Session(date: session.startedAt, isDeload: session.isDeload, entries: group.map {
                    (muscles: $0.exercise?.muscles ?? [], sets: $0.done.count)
                })
            }
        }
        return WeekVolume.series(sessions, weeks: weeks, firstSession: firstSessionDate(in: context), now: now)
    }

    /// Durée estimée et indication de sa source.
    static func estimatedDuration(of template: WorkoutTemplate, in context: ModelContext) -> (TimeInterval, Bool) {
        let name = template.name
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.name == name && $0.endedAt != nil && $0.isDeload == false },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 10
        let past = (try? context.fetch(descriptor)) ?? []
        if let median = SessionDuration.median(past.compactMap(\.duration)) { return (median, true) }
        return (SessionDuration.fromPlan(template.exercises.map { (sets: $0.sets, rest: $0.restSeconds) }), false)
    }

    /// Records battus par les exercices d'une séance, face à ce qui la précède.
    static func newRecords(in session: WorkoutSession) -> [(exercise: Exercise, record: NewRecord)] {
        guard !session.isDeload else { return [] }
        var seen = Set<String>()
        return session.ordered.compactMap { entry in
            guard let exercise = entry.exercise, seen.insert(exercise.key).inserted else { return nil }
            let done = session.ordered.filter { $0.exercise === exercise }.flatMap(\.done)
            let past = history(of: exercise).filter { $0.date < session.startedAt }
            return NewRecord.detect(current: done, history: past).map { (exercise, $0) }
        }
    }
}

extension WorkoutSession {
    var duration: TimeInterval? { endedAt.map { $0.timeIntervalSince(startedAt) } }
    var doneSetCount: Int { exercises.reduce(0) { $0 + $1.done.count } }

    func isSimilar(to other: WorkoutSession) -> Bool {
        SimilarSessions.match(
            template: (templateID, other.templateID), name: (name, other.name),
            exercises: (Set(exercises.compactMap(\.exercise?.key)), Set(other.exercises.compactMap(\.exercise?.key))))
    }
}
