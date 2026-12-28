import FitCore
import Foundation
import SwiftData

/// Fiche de free-exercise-db (domaine public), embarquée et en lecture seule.
struct CatalogEntry: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let equipment: String?
    let mechanic: String?
    let category: String
    let primary: [String]
    let secondary: [String]
    let instructions: [String]
    let images: Int

    /// Muscles en français, le principal en premier, sans doublon.
    var muscles: [String] {
        var result: [String] = []
        for muscle in (primary + secondary).compactMap({ Catalog.muscleNames[$0] }) where !result.contains(muscle) {
            result.append(muscle)
        }
        return result
    }

    var equipmentName: String { equipment.flatMap { Catalog.equipmentNames[$0] } ?? "Autre" }

    func imageURL(_ index: Int) -> URL? {
        Bundle.main.url(forResource: "\(id)_\(index)", withExtension: "jpg")
    }
}

struct FrenchSheet: Decodable, Sendable {
    let catalog: String
    let steps: [String]
}

enum Catalog {
    static let entries: [CatalogEntry] = load("catalog")
    static let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
    /// Par clé d'exercice du programme.
    static let french: [String: FrenchSheet] = load("french")

    private static func load<T: Decodable>(_ name: String) -> T {
        // Fichiers embarqués dans l'app : une erreur ici est un bug de compilation.
        let url = Bundle.main.url(forResource: name, withExtension: "json")!
        return try! JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    static func entry(forKey key: String) -> CatalogEntry? {
        if let sheet = french[key] { return byID[sheet.catalog] }
        return key.hasPrefix("lib-") ? byID[String(key.dropFirst(4))] : nil
    }

    static let muscleNames = [
        "chest": "Pectoraux", "lats": "Dos", "middle back": "Dos", "lower back": "Lombaires",
        "shoulders": "Épaules", "traps": "Trapèzes", "biceps": "Biceps", "triceps": "Triceps",
        "forearms": "Avant-bras", "abdominals": "Abdominaux", "quadriceps": "Quadriceps",
        "hamstrings": "Ischio-jambiers", "glutes": "Fessiers", "calves": "Mollets",
        "abductors": "Abducteurs", "adductors": "Adducteurs", "neck": "Cou",
    ]
    static let allMuscles = Set(muscleNames.values).sorted()

    static let equipmentNames = [
        "body only": "Poids du corps", "barbell": "Barre", "dumbbell": "Haltères", "cable": "Poulie",
        "machine": "Machine", "kettlebells": "Kettlebell", "bands": "Élastique",
        "medicine ball": "Médecine-ball", "exercise ball": "Swiss ball", "foam roll": "Rouleau",
        "e-z curl bar": "Barre EZ", "other": "Autre",
    ]
}

extension Store {
    /// L'exercice de la base correspondant à une fiche, créé au besoin.
    static func exercise(for entry: CatalogEntry, in context: ModelContext) throws -> Exercise {
        let keys = Catalog.french.filter { $0.value.catalog == entry.id }.keys.sorted() + ["lib-\(entry.id)"]
        let all = try context.fetch(FetchDescriptor<Exercise>())
        for key in keys {
            if let found = all.first(where: { $0.key == key }) { return found }
        }
        let exercise = Exercise(
            key: "lib-\(entry.id)", name: entry.name, muscles: entry.muscles, equipment: entry.equipmentName,
            increment: entry.equipment == "dumbbell" || entry.mechanic == "isolation" ? 1 : 2.5
        )
        context.insert(exercise)
        return exercise
    }

    static func append(_ exercise: Exercise, to template: WorkoutTemplate, in context: ModelContext) {
        let item = TemplateExercise(
            position: (template.exercises.map(\.position).max() ?? -1) + 1,
            sets: 3, repMin: 9, repMax: 12, restSeconds: 90
        )
        context.insert(item)
        item.exercise = exercise
        item.template = template
        context.saveReporting()
    }

    typealias History = [ExerciseSession]

    /// Séances terminées d'un exercice avec au moins une série de travail, de la plus ancienne à la plus récente.
    static func history(of exercise: Exercise) -> History {
        let key = exercise.key
        let predicate = #Predicate<SessionExercise> { $0.exercise?.key == key && $0.session?.endedAt != nil }
        guard let context = exercise.modelContext else { return [] }
        return histories(matching: predicate, in: context)[key] ?? []
    }

    /// Historique de tous les exercices, par clé, en une seule lecture.
    static func histories(in context: ModelContext) -> [String: History] {
        histories(matching: #Predicate { $0.session?.endedAt != nil }, in: context)
    }

    private static func histories(
        matching predicate: Predicate<SessionExercise>, in context: ModelContext
    ) -> [String: History] {
        var descriptor = FetchDescriptor(predicate: predicate)
        // Charge les séries avec leurs exercices, au lieu d'une lecture par ligne.
        descriptor.relationshipKeyPathsForPrefetching = [\.sets, \.session, \.exercise]
        // Un exercice présent deux fois dans une séance n'y compte qu'une fois.
        var result: [String: [Date: ExerciseSession]] = [:]
        for entry in (try? context.fetch(descriptor)) ?? [] {
            guard let key = entry.exercise?.key, let session = entry.session else { continue }
            let done = entry.done
            if done.isEmpty { continue }
            result[key, default: [:]][session.startedAt, default: ExerciseSession(
                date: session.startedAt, name: session.name, isDeload: session.isDeload, sets: []
            )].sets += done
        }
        return result.mapValues { $0.values.sorted { $0.date < $1.date } }
    }

    /// Les séances d'un intervalle, sans charger le reste du carnet.
    static func sessions(in week: DateInterval) -> Predicate<WorkoutSession> {
        let start = week.start, end = week.end
        return #Predicate { $0.startedAt >= start && $0.startedAt < end }
    }

    static func weeklyVolume(_ sessions: [WorkoutSession], week: DateInterval) -> [String: Double] {
        Volume.perMuscle(
            sessions
                .filter { $0.endedAt != nil && $0.startedAt >= week.start && $0.startedAt < week.end }
                .flatMap(\.exercises)
                .map { (muscles: $0.exercise?.muscles ?? [], sets: $0.done.count) }
        )
    }
}
