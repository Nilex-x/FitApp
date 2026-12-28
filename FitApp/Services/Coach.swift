import FitCore
import Foundation
import FoundationModels
import SwiftData

/// Coach sur l'appareil. Le modèle choisit et rédige ; il ne calcule ni charge ni volume.
@MainActor
enum Coach {
    static var model: SystemLanguageModel { .default }
    static var isAvailable: Bool { model.availability == .available }

    /// Nil si le modèle est prêt.
    static var unavailableReason: String? {
        switch model.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Active Apple Intelligence dans Réglages."
        case .unavailable(.modelNotReady): "Le modèle se télécharge. Réessaie plus tard."
        case .unavailable: "Cet appareil ne permet pas d'utiliser le coach."
        }
    }

    /// Remplaçants possibles, tirés de la bibliothèque : même muscle principal, exercices de force.
    static func candidates(muscle: String, excluding id: String?, equipment: String, limit: Int = 12) -> [CatalogEntry] {
        let all = Catalog.entries.filter { entry in
            entry.id != id && entry.category == "strength" && entry.muscles.first == muscle
                && Equipment.allows(entry.equipmentName)
                && (equipment == "Tous" || entry.equipmentName == equipment)
        }
        // Les mouvements les plus courants ont souvent les noms les plus courts.
        return Array(all.sorted { ($0.name.count, $0.name) < ($1.name.count, $1.name) }.prefix(limit))
    }

    /// Les erreurs du modèle sont techniques et en anglais.
    static func message(for error: Error) -> String {
        (error as? NoSuggestion)?.errorDescription ?? "Le modèle n'a pas pu répondre. Réessaie dans un instant."
    }

    struct Suggestion: Identifiable {
        let entry: CatalogEntry
        let reason: String
        var id: String { entry.id }
    }

    struct NoSuggestion: LocalizedError {
        var errorDescription: String? { "Le coach n'a rien proposé d'exploitable. Réessaie." }
    }

    static func replacements(for name: String, muscle: String, equipment: String, catalogID: String?) async throws -> [Suggestion] {
        let tool = SearchExercisesTool(muscle: muscle, excluded: catalogID)
        let session = LanguageModelSession(tools: [tool], instructions: """
            Tu aides à remplacer un exercice de musculation quand la machine est prise. Réponds en français.
            Appelle d'abord l'outil chercherExercices, puis choisis uniquement parmi les numéros qu'il renvoie.
            Préfère un matériel différent de celui qui est occupé. Ne parle jamais de charge, de reps ni de séries.
            """)
        let response = try await session.respond(
            to: "La place est prise pour « \(name) » (matériel : \(equipment), muscle : \(muscle)). Propose des remplaçants.",
            generating: Picks.self
        )
        // Le code a le dernier mot : seuls les numéros renvoyés par l'outil sont acceptés.
        let found = await tool.found.entries
        var seen = Set<String>()
        let suggestions = response.content.choix.compactMap { pick -> Suggestion? in
            guard found.indices.contains(pick.numero - 1), seen.insert(found[pick.numero - 1].id).inserted else { return nil }
            return Suggestion(entry: found[pick.numero - 1], reason: pick.raison)
        }
        guard !suggestions.isEmpty else { throw NoSuggestion() }
        return suggestions
    }

    static func summary(of report: WeeklyReport) async throws -> String {
        let session = LanguageModelSession(instructions: """
            Tu es un coach de musculation. Résume la semaine en français, en 3 ou 4 phrases, en tutoyant.
            Utilise seulement les faits donnés. N'invente aucun chiffre, ne fais aucun calcul,
            ne propose aucune charge.
            """)
        return try await session.respond(to: report.lines.joined(separator: "\n")).content
    }

    @Generable
    struct Picks {
        @Guide(description: "Entre un et trois remplaçants", .count(1...3))
        var choix: [Pick]
    }

    @Generable
    struct Pick {
        @Guide(description: "Numéro renvoyé par l'outil")
        var numero: Int
        @Guide(description: "Raison du choix, une phrase courte en français")
        var raison: String
    }
}

actor FoundExercises {
    private(set) var entries: [CatalogEntry] = []

    /// Renvoie le numéro (à partir de 1) du premier ajouté.
    func append(_ new: [CatalogEntry]) -> Int {
        let first = entries.count + 1
        entries += new
        return first
    }
}

struct SearchExercisesTool: Tool {
    let name = "chercherExercices"
    let description = "Liste les exercices de la bibliothèque qui travaillent le même muscle."
    let muscle: String
    let excluded: String?
    let found = FoundExercises()

    @Generable
    struct Arguments {
        @Guide(description: "Matériel souhaité", .anyOf(["Tous", "Haltères", "Barre", "Poulie", "Machine", "Poids du corps"]))
        var materiel: String
    }

    func call(arguments: Arguments) async throws -> String {
        let entries = await Coach.candidates(muscle: muscle, excluding: excluded, equipment: arguments.materiel)
        guard !entries.isEmpty else { return "Aucun exercice. Réessaie avec « Tous »." }
        let first = await found.append(entries)
        return entries.enumerated()
            .map { "\(first + $0.offset). \($0.element.name) (\($0.element.equipmentName))" }
            .joined(separator: "\n")
    }
}

extension Store {
    /// Remplace un exercice en cours de séance. Les séries déjà faites restent sur l'ancien ;
    /// le remplaçant reprend les séries restantes, avec ses propres charges.
    static func replace(_ entry: SessionExercise, with exercise: Exercise, in context: ModelContext) {
        guard let session = entry.session, entry.exercise !== exercise else { return }
        let remaining = entry.ordered.filter { $0.completedAt == nil }
        guard !remaining.isEmpty else { return }
        let previous = lastPerformance(of: exercise).sets
        let values = Progression.prefill(previous: previous, count: (entry.sets.map(\.position).max() ?? 0) + 1,
                                         repMin: entry.repMin)
        let target: SessionExercise
        if remaining.count == entry.sets.count {
            target = entry
        } else {
            for other in session.exercises where other.position > entry.position { other.position += 1 }
            target = SessionExercise(position: entry.position + 1, supersetGroup: entry.supersetGroup,
                                     repMin: entry.repMin, repMax: entry.repMax, restSeconds: entry.restSeconds)
            context.insert(target)
            target.cycleLoad = entry.cycleLoad
            target.session = session
            // L'exercice remplacé garde son objectif : interrompu, il ne fait pas monter la charge.
            target.plannedSets = remaining.count { !$0.isWarmup }
        }
        target.exercise = exercise
        target.adviceDismissed = false
        for set in remaining {
            // La charge d'échauffement de l'ancien exercice ne vaut pas pour le nouveau.
            set.weight = set.isWarmup ? nil : values[set.position].weight.map {
                CycleWeek(load: target.cycleLoad).apply(to: $0, step: exercise.increment)
            }
            if !set.isWarmup { set.reps = values[set.position].reps }
            set.sessionExercise = target
        }
        context.saveReporting()
    }

    static func weeklyReport(sessions: [WorkoutSession], weights: [BodyWeight], now: Date = .now,
                             goals: [String: Goal] = Goal.resolved([:])) -> WeeklyReport {
        let week = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: now)!
        let inWeek = sessions.filter { $0.endedAt != nil && $0.startedAt >= week.start && $0.startedAt < week.end }
        return WeeklyReport(
            sessions: inWeek.count,
            sets: inWeek.flatMap(\.exercises).reduce(0) { $0 + $1.done.count },
            muscleSets: weeklyVolume(inWeek, week: week),
            feelings: inWeek.compactMap(\.feeling),
            weightChange: WeightTrend.weeklyChange(weights.map { (date: $0.date, kg: $0.kg) }, now: now),
            goals: goals
        )
    }
}
