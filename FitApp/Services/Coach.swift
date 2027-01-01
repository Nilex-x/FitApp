import FitCore
import Foundation
import FoundationModels
import SwiftData

/// Coach sur l'appareil. Le modèle classe, désigne et rédige ; il ne calcule rien.
/// Seul le modèle local est utilisé : aucune donnée ne quitte l'iPhone.
@MainActor
enum Coach {
    static var model: SystemLanguageModel { .default }
    static var isAvailable: Bool { model.availability == .available }

    /// Nil si le modèle est prêt. Les fonctions calculées restent disponibles sans lui.
    static var unavailableReason: String? { reason(for: model.availability) }

    static func reason(for availability: SystemLanguageModel.Availability) -> String? {
        switch availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence n’est pas activé. Active-le dans Réglages."
        case .unavailable(.modelNotReady): "Le modèle se télécharge. Réessaie plus tard."
        case .unavailable: "Cet iPhone ne prend pas en charge le modèle."
        }
    }

    /// Exercices de force de la bibliothèque : même muscle principal, matériel disponible.
    static func candidates(muscle: String, excluding id: String?, equipment: String, limit: Int = 12) -> [CatalogEntry] {
        let all = Catalog.entries.filter { entry in
            entry.id != id && entry.category == "strength" && entry.muscles.first == muscle
                && Equipment.allows(entry.equipmentName)
                && (equipment == "Tous" || entry.equipmentName == equipment)
        }
        // Les mouvements les plus courants ont souvent les noms les plus courts.
        return Array(all.sorted { ($0.name.count, $0.name) < ($1.name.count, $1.name) }.prefix(limit))
    }

    enum Intent: String, CaseIterable {
        case progress = "progression", muscles, records, week = "semaine", medical, other = "autre"
    }

    @Generable
    struct Classification {
        @Guide(description: "progression d'un exercice, muscles négligés, records, semaine, medical (douleur, blessure, santé) ou autre",
               .anyOf(["progression", "muscles", "records", "semaine", "medical", "autre"]))
        var cas: String
    }

    static let medicalAnswer = "Le coach ne donne pas d’avis médical. Pour une douleur ou une blessure, consulte un professionnel de santé."

    static func classify(_ question: String) async throws -> Intent {
        let session = LanguageModelSession(instructions: "Tu classes une question posée en français à un carnet de musculation.")
        let response = try await session.respond(to: question, generating: Classification.self)
        return Intent(rawValue: response.content.cas) ?? .other
    }

    /// L'exercice nommé dans la question, cherché par le code.
    static func exercise(in question: String, among exercises: [Exercise]) -> Exercise? {
        func words(_ text: String) -> Set<String> {
            Set(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
                .split { !$0.isLetter }.map(String.init).filter { $0.count > 2 })
        }
        let asked = words(question)
        let scored = exercises.map { ($0, words($0.name).intersection(asked).count) }.filter { $0.1 > 0 }
        guard let best = scored.map(\.1).max() else { return nil }
        let matches = scored.filter { $0.1 == best }
        // Deux exercices aussi proches : à l'utilisateur de choisir.
        return matches.count == 1 ? matches[0].0 : nil
    }

    /// Un court texte à partir des faits. Nil s'il contient un chiffre qu'ils n'ont pas.
    static func write(_ facts: [Fact]) async throws -> String? {
        let session = LanguageModelSession(instructions: """
            Tu es un coach de musculation. Réponds en français, en 2 ou 3 phrases, en tutoyant.
            Utilise seulement les faits donnés, sans changer leur sens. N'invente aucun chiffre,
            ne fais aucun calcul, ne propose aucune charge et ne donne aucun avis médical.
            """)
        let text = try await session.respond(to: facts.prefix(6).map(\.text).joined(separator: "\n")).content
        return NumberGuard.accepts(text, facts: Array(facts.prefix(6))) ? text : nil
    }

    @Generable
    struct Pick {
        @Guide(description: "Numéro de l'exercice conseillé dans la liste")
        var numero: Int
    }

    /// Le modèle désigne un des candidats calculés par le code.
    static func advise(replacing name: String, among entries: [CatalogEntry]) async throws -> CatalogEntry? {
        let list = entries.prefix(8).enumerated().map { "\($0.offset + 1). \($0.element.name) (\($0.element.equipmentName))" }
        let session = LanguageModelSession(instructions: "Tu choisis l'exercice de musculation qui remplace le mieux un autre.")
        let pick = try await session.respond(
            to: "Exercice à remplacer : \(name)\n\(list.joined(separator: "\n"))", generating: Pick.self).content
        return entries.prefix(8).enumerated().first { $0.offset + 1 == pick.numero }?.element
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
        // Comme au démarrage : la série ajoutée part de la dernière série prévue.
        let lastPlanned = entry.sets.filter { $0.setKind.countsForProgression }.map(\.position).max()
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
            // Un échauffement a un rang négatif : il n'a pas de valeur préremplie et garde ses reps.
            // La charge de l'ancien exercice ne vaut pas pour le nouveau.
            if set.isWarmup {
                set.weight = nil
            } else {
                let extra = !set.setKind.countsForProgression
                let value = values[extra ? min(set.position, lastPlanned ?? set.position) : set.position]
                var weight = value.weight.map {
                    CycleWeek(load: target.cycleLoad).apply(to: $0, step: exercise.increment)
                }
                if set.setKind == .dropset {
                    weight = weight.map { CycleWeek(load: -20).apply(to: $0, step: exercise.increment) }
                }
                set.weight = weight
                set.reps = value.reps
            }
            set.sessionExercise = target
        }
        context.saveReporting()
    }
}
