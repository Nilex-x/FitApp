import FitCore
import Foundation
import SwiftData

/// Les faits et les propositions du coach. Tout est calculé ici, avec ou sans modèle.
@MainActor
extension Store {
    static func progressFacts(_ exercise: Exercise) -> [Fact] {
        CoachFacts.progress(exercise: exercise.name, history: history(of: exercise))
    }

    /// Les exercices qui ont un historique, le plus récent d'abord.
    static func practisedExercises(_ context: ModelContext) -> [Exercise] {
        let histories = histories(in: context)
        return ((try? context.fetch(FetchDescriptor<Exercise>())) ?? [])
            .filter { histories[$0.key] != nil }
            .sorted { (histories[$0.key]!.last!.date, $1.name) > (histories[$1.key]!.last!.date, $0.name) }
    }

    static func recordFacts(_ context: ModelContext, limit: Int = 6) -> [Fact] {
        let histories = histories(in: context)
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let facts = exercises.compactMap { exercise -> (Date, Fact)? in
            guard let history = histories[exercise.key],
                  let fact = CoachFacts.records(exercise: exercise.name, history: history).first,
                  let record = PersonalRecord.all(in: history.filter { !$0.isDeload }).first else { return nil }
            return (record.session.date, fact)
        }
        let recent = facts.sorted { $0.0 > $1.0 }.prefix(limit).map(\.1)
        return recent.isEmpty
            ? [Fact(id: "record.none", text: "Aucun record pour l’instant.", rule: "Décharges exclues.")] : Array(recent)
    }

    static func neglectedFacts(_ context: ModelContext, now: Date = .now) -> [Fact] {
        let week = DateInterval(start: now.addingTimeInterval(-7 * 86_400), end: now.addingTimeInterval(1))
        let sessions = finishedSessions(since: week.start, in: context)
        var sources: [String: [SourceRef]] = [:]
        for session in sessions {
            for entry in session.ordered where !entry.done.isEmpty {
                guard let exercise = entry.exercise else { continue }
                let source = SourceRef(label: "\(session.name) · \(exercise.name)", lines: entry.done.map(CoachFacts.describe))
                for muscle in exercise.muscles { sources[muscle, default: []].append(source) }
            }
        }
        return CoachFacts.neglected(volume: weeklyVolume(sessions, week: week), goals: goals(in: context), sources: sources)
    }

    /// Le bilan d'une semaine, du lundi au dimanche.
    static func weekFacts(_ context: ModelContext, containing date: Date = .now, now: Date = .now) -> [Fact] {
        let calendar = Calendar.isoWeek
        let week = calendar.dateInterval(of: .weekOfYear, for: date)!
        let previousStart = calendar.date(byAdding: .weekOfYear, value: -1, to: week.start)!
        let both = finishedSessions(since: previousStart, before: week.end, in: context)
        let sessions = both.filter { $0.startedAt >= week.start }.reversed()
        let count = { (list: [WorkoutSession]) in list.reduce(0) { $0 + $1.doneSetCount } }
        let sources = sessions.map { session in
            SourceRef(label: "\(session.name) · \(session.startedAt.formatted(.dateTime.weekday(.wide).day().month()))",
                      lines: session.ordered.filter { !$0.done.isEmpty }
                          .map { "\($0.exercise?.name ?? "Exercice") : \(formatSetCount($0.done.count))" })
        }
        let sets = count(Array(sessions)), before = count(both.filter { $0.startedAt < week.start })
        var facts = [Fact(
            id: "week.sessions",
            text: "Séances terminées : \(sessions.count). Séries de travail : \(sets), contre \(before) la semaine d’avant.",
            rule: "Du lundi au dimanche, échauffements exclus.", sources: sources)]
        guard !sessions.isEmpty else { return facts }

        let volume = weeklyVolume(Array(sessions), week: week)
        let goals = goals(in: context)
        let below = goals.keys.sorted().filter { (volume[$0] ?? 0) < goals[$0]!.minimum }
        let above = goals.keys.sorted().filter { (volume[$0] ?? 0) > goals[$0]!.maximum }
        let rule = "Le muscle principal compte 1 par série, les autres 0,5. Objectifs réglés dans l’app."
        func list(_ muscles: [String]) -> String {
            muscles.map { "\($0) (\(CoachFacts.number(volume[$0] ?? 0)))" }.joined(separator: ", ")
        }
        if !below.isEmpty { facts.append(Fact(id: "week.below", text: "Sous l’objectif : \(list(below)).", rule: rule, sources: sources)) }
        if !above.isEmpty { facts.append(Fact(id: "week.above", text: "Au-dessus de l’objectif : \(list(above)).", rule: rule, sources: sources)) }

        let records = sessions.flatMap { session in
            newRecords(in: session).map { "\($0.exercise.name) : \(recordMessage($0.record))" }
        }
        if !records.isEmpty {
            facts.append(Fact(id: "week.records", text: "Records : \(records.joined(separator: " ; ")).",
                              rule: "Comparé à tout ce qui précède, après 3 séances d’historique.", sources: sources))
        }
        var seen = Set<String>()
        for exercise in sessions.flatMap(\.ordered).compactMap(\.exercise) where seen.insert(exercise.key).inserted {
            let history = history(of: exercise).filter { $0.date < week.end }
            if let trend = Trend.detect(history) {
                facts.append(Fact(id: "week.trend.\(exercise.key)", text: "\(exercise.name) : \(trend.message.lowercased()).",
                                  rule: "Meilleur des 3 dernières séances contre les 3 précédentes.",
                                  sources: CoachFacts.progress(exercise: exercise.name, history: history).first?.sources ?? []))
            }
        }
        let feelings = sessions.compactMap(\.feeling)
        if !feelings.isEmpty {
            let text = ["facile", "correct", "dur"].compactMap { feeling in
                let n = feelings.count { $0 == feeling }
                return n > 0 ? "\(feeling) \(n) fois" : nil
            }.joined(separator: ", ")
            facts.append(Fact(id: "week.feeling", text: "Ressenti : \(text).", rule: "Noté à la fin de chaque séance.", sources: sources))
        }
        if week.contains(now) {
            let weights = (try? context.fetch(FetchDescriptor<BodyWeight>(sortBy: [SortDescriptor(\.date)]))) ?? []
            if let change = WeightTrend.weeklyChange(weights.map { (date: $0.date, kg: $0.kg) }, now: now) {
                let value = change.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
                facts.append(Fact(id: "week.weight", text: "Poids : \(change >= 0 ? "+" : "")\(value) kg par semaine.",
                                  rule: "Tendance sur les 3 dernières semaines."))
            }
        }
        return facts
    }

    /// La fiche d'un exercice de la base, ou nil pour un exercice inconnu de la bibliothèque.
    static func alternatives(for exercise: Exercise, busy: Set<String> = [], in context: ModelContext) -> [CatalogEntry] {
        guard let muscle = exercise.muscles.first else { return [] }
        let own = Catalog.entry(forKey: exercise.key)
        let entries = Coach.candidates(muscle: muscle, excluding: own?.id, equipment: "Tous", limit: .max)
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let histories = histories(in: context)
        var known: [String: Exercise] = [:]
        for other in exercises {
            if let id = Catalog.entry(forKey: other.key)?.id { known[id] = other }
        }
        let ranked = Alternatives.rank(entries.map { entry in
            let other = known[entry.id]
            return .init(id: entry.id, name: entry.name, equipment: entry.equipmentName, mechanic: entry.mechanic,
                         favorite: other?.preference == "favorite", avoided: other?.preference == "avoid",
                         lastDone: other.flatMap { histories[$0.key]?.last?.date })
        }, mechanic: own?.mechanic, busy: busy)
        return ranked.compactMap { Catalog.byID[$0.id] }
    }

    /// La séance du jour telle qu'elle serait lancée.
    static func fitItems(_ template: WorkoutTemplate, deload: Bool, now: Date = .now) -> [SessionFit.Item] {
        let week = template.program?.currentWeek(now: now)?.week ?? CycleWeek()
        return template.ordered.filter { $0.exercise != nil }.enumerated().map { index, item in
            let exercise = item.exercise!
            return .init(id: index, name: exercise.name, muscles: exercise.muscles,
                         sets: plannedKinds(item, week: week, deload: deload).kinds.count, rest: item.restSeconds,
                         isolation: Catalog.entry(forKey: exercise.key)?.mechanic == "isolation", group: item.supersetGroup)
        }
    }

    struct Adaptation {
        var plan: SessionFit.Plan
        /// Exercices dont le matériel manque : par quoi les remplacer. Nil : à retirer.
        var swaps: [Int: CatalogEntry?]
        var notes: [String]
    }

    static func adaptation(
        _ template: WorkoutTemplate, minutes: Int, unavailable: Set<String>, keepFirst: Bool, supersets: Bool,
        deload: Bool, in context: ModelContext
    ) -> Adaptation {
        var items = fitItems(template, deload: deload)
        let exercises = template.ordered.compactMap(\.exercise)
        var swaps: [Int: CatalogEntry?] = [:]
        var notes: [String] = []
        var used = Set(exercises.compactMap { Catalog.entry(forKey: $0.key)?.id })
        for (index, exercise) in exercises.enumerated() {
            guard unavailable.contains(exercise.equipment) || !Equipment.allows(exercise.equipment) else { continue }
            let other = alternatives(for: exercise, busy: unavailable, in: context).first { !used.contains($0.id) }
            swaps[index] = .some(other)
            if let other {
                used.insert(other.id)
                notes.append("\(exercise.name) → \(other.name) (\(exercise.equipment) indisponible)")
                items[index].name = other.name
                items[index].isolation = other.mechanic == "isolation"
            } else {
                notes.append("\(exercise.name) retiré : aucun remplaçant avec ton matériel")
            }
        }
        items.removeAll { swaps[$0.id] != nil && swaps[$0.id]! == nil }
        return Adaptation(plan: SessionFit.fit(items, minutes: minutes, keepFirst: keepFirst, supersets: supersets),
                          swaps: swaps, notes: notes)
    }

    /// Lance la séance du jour adaptée. Le programme n'est pas modifié, et le nombre de séries
    /// prévues ne baisse pas : en faire moins ne doit pas déclencher une hausse de charge.
    @discardableResult
    static func start(
        _ adaptation: Adaptation, from template: WorkoutTemplate, deload: Bool, in context: ModelContext
    ) throws -> WorkoutSession {
        // Les remplaçants sont créés avant la séance : un échec ne laisse rien à moitié fait.
        var replacements: [Int: Exercise] = [:]
        for case let (index, entry?) in adaptation.swaps { replacements[index] = try exercise(for: entry, in: context) }
        let session = startSession(from: template, deload: deload, in: context)
        let entries = session.ordered
        for (index, entry) in entries.enumerated() {
            guard let item = adaptation.plan.items.first(where: { $0.id == index }) else {
                removeRemaining(of: entry, in: context)
                continue
            }
            if let other = replacements[index] { replace(entry, with: other, in: context) }
            for set in entry.ordered.suffix(max(0, entry.sets.count - item.sets)) {
                set.sessionExercise = nil
                context.delete(set)
            }
            entry.restSeconds = item.rest
            entry.supersetGroup = item.group
        }
        try context.save()
        return session
    }
}
