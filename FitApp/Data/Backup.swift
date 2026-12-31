import FitCore
import Foundation
import SwiftData

/// Sauvegarde complète en JSON. Les dates gardent leur valeur exacte,
/// ce qui sert à reconnaître les doublons à la restauration.
struct Backup: Codable {
    static let currentVersion = 9

    var version = Backup.currentVersion
    var createdAt: Date
    var exercises: [ExerciseData]
    var templates: [TemplateData]
    var sessions: [SessionData]
    var weights: [WeightData]
    /// Absents des sauvegardes d'avant la version 5.
    var goals: [GoalData]?
    var plannedDays: [DayData]?
    /// Absents des sauvegardes d'avant la version 6.
    var programs: [ProgramData]?
    var equipment: [String]?
    /// Absents des sauvegardes d'avant la version 7.
    var preferences: [String: Double]?
    var trash: [TrashedSession]?
    /// Absents des sauvegardes d'avant la version 9.
    var profile: ProfileData?
    var foods: [FoodData]?
    var meals: [MealData]?

    struct ProfileData: Codable {
        var weightKg, bodyFat, activity, surplus, deficit, proteinPerKg, fatPerKg: Double
        var goal: String
        var followsWeighIns: Bool
    }

    struct FoodData: Codable {
        var name, unit: String
        var protein, carbs, fat, kcal: Double
    }

    struct MealData: Codable {
        var day, meal: Int
        var createdAt: Date
        var name, unit: String
        var quantity, protein, carbs, fat, kcal: Double
    }

    struct TrashedSession: Codable {
        var deletedAt: Date
        var session: SessionData
    }

    struct ProgramData: Codable {
        var uid: UUID
        var name: String
        var position: Int
        var isActive, isArchived: Bool
        var cycle: [CycleWeek]?
        var cycleStart: Date?
    }

    struct GoalData: Codable {
        var muscle: String
        var minimum, maximum: Double
    }

    struct DayData: Codable {
        var day: Int
        var workout: String?
    }

    struct ExerciseData: Codable {
        var key: String
        var name: String
        var muscles: [String]
        var equipment: String
        var increment: Double
        var note, seat, backrest, handle, pulley, machineID: String?
        var progression: String?
        var preference: String?
    }

    struct TemplateData: Codable {
        var name: String
        var weekdays: [Int]
        var position: Int
        var items: [ItemData]
        var uid: UUID?
        var program: UUID?
    }

    struct ItemData: Codable {
        var exercise: String
        var position, sets, repMin, repMax, restSeconds: Int
        var supersetGroup: Int?
        var kind: String?
    }

    struct SessionData: Codable {
        var startedAt: Date
        var endedAt: Date
        var name: String
        var feeling: String?
        var isDeload: Bool
        var note: String?
        var entries: [EntryData]
        var templateID: UUID?
        var cycleWeek: Int?
    }

    struct EntryData: Codable {
        var exercise: String?
        var position, repMin, repMax, restSeconds: Int
        var supersetGroup: Int?
        var plannedSets: Int?
        var sets: [SetData]
        var cycleLoad: Double?
        var adviceDismissed: Bool?
    }

    struct SetData: Codable {
        var position: Int
        var weight: Double?
        var reps: Int
        var difficulty: String?
        var muscleFailure: Bool?
        var completedAt: Date?
        var isWarmup: Bool?
        var rir: Int?
        var kind: String?
    }

    struct WeightData: Codable {
        var date: Date
        var kg: Double
        var source: String
        var healthUUID: UUID?
    }

    struct Summary: Equatable {
        var sessions = 0
        var weights = 0
    }

    enum Failure: LocalizedError, Equatable {
        case unreadable, newerVersion, invalid(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: "Ce fichier n'est pas une sauvegarde FitApp."
            case .newerVersion: "Sauvegarde créée par une version plus récente de FitApp."
            case .invalid(let detail): "Sauvegarde incohérente : \(detail)."
            }
        }
    }

    func encoded() throws -> Data { try JSONEncoder().encode(self) }

    /// Lit et vérifie tout le fichier avant la moindre écriture.
    static func decode(_ data: Data) throws -> Backup {
        struct Header: Decodable { var version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw Failure.unreadable }
        guard header.version <= currentVersion else { throw Failure.newerVersion }
        guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { throw Failure.unreadable }
        try backup.validate()
        return backup
    }

    /// Les bornes sont celles des réglages de l'app : hors bornes, un écran planterait.
    func validate() throws {
        // Les séances supprimées respectent les mêmes règles que les autres.
        if let trash, !trash.isEmpty {
            try Backup(createdAt: createdAt, exercises: exercises, templates: [], sessions: trash.map(\.session),
                       weights: []).validate()
        }
        try validateNutrition()
        let keys = Set(exercises.map(\.key))
        guard keys.count == exercises.count else { throw Failure.invalid("exercice en double") }
        let positions = 0..<10_000
        let cycles = (programs ?? []).compactMap(\.cycle)
        guard Set((programs ?? []).map(\.uid)).count == (programs ?? []).count,
              cycles.allSatisfy({ $0.count <= 12 && $0.allSatisfy { week in
                  (-10...10).contains(week.sets) && (-20...20).contains(week.reps) && (-50...50).contains(week.load)
              } })
        else { throw Failure.invalid("programme hors limites") }
        guard (goals ?? []).allSatisfy({ $0.minimum >= 0 && $0.minimum <= $0.maximum && $0.maximum <= 100 })
        else { throw Failure.invalid("objectif hors limites") }
        // Les échauffements ont des rangs négatifs.
        let setPositions = -100..<10_000
        for template in templates {
            guard positions.contains(template.position), template.items.allSatisfy({ positions.contains($0.position) })
            else { throw Failure.invalid("position hors limites") }
            guard template.weekdays.allSatisfy((1...7).contains) else { throw Failure.invalid("jour inconnu") }
            for item in template.items {
                guard keys.contains(item.exercise) else { throw Failure.invalid("exercice manquant") }
                guard (1...10).contains(item.sets), item.repMin >= 1, item.repMin <= item.repMax,
                      item.repMax <= 50, (0...600).contains(item.restSeconds)
                else { throw Failure.invalid("réglage de programme hors limites") }
            }
        }
        guard exercises.allSatisfy({ (0...100).contains($0.increment) }),
              sessions.flatMap(\.entries).allSatisfy({ (-50...50).contains($0.cycleLoad ?? 0) })
        else { throw Failure.invalid("charge hors limites") }
        for entry in sessions.flatMap(\.entries) {
            if let key = entry.exercise, !keys.contains(key) { throw Failure.invalid("exercice manquant") }
            guard positions.contains(entry.position),
                  entry.sets.allSatisfy({ setPositions.contains($0.position) && ($0.position >= 0 || $0.isWarmup == true)
                      && (0...10_000).contains($0.reps)
                      && ($0.rir.map { (0...10).contains($0) } ?? true)
                      && ($0.difficulty.map { SetEffort(rawValue: $0) != nil } ?? true) })
            else { throw Failure.invalid("série hors limites") }
        }
    }
}

extension Backup.SessionData {
    /// Nil pour une séance en cours.
    @MainActor init?(_ session: WorkoutSession) {
        guard let endedAt = session.endedAt else { return nil }
        self.init(
            startedAt: session.startedAt, endedAt: endedAt, name: session.name,
            feeling: session.feeling, isDeload: session.isDeload, note: session.note,
            entries: session.ordered.map { entry in
                .init(exercise: entry.exercise?.key, position: entry.position, repMin: entry.repMin,
                      repMax: entry.repMax, restSeconds: entry.restSeconds,
                      supersetGroup: entry.supersetGroup, plannedSets: entry.plannedSets,
                      sets: entry.ordered.map {
                          .init(position: $0.position, weight: $0.weight, reps: $0.reps,
                                difficulty: $0.difficulty, muscleFailure: $0.muscleFailure,
                                completedAt: $0.completedAt, isWarmup: $0.isWarmup, rir: $0.rir, kind: $0.kind)
                      }, cycleLoad: entry.cycleLoad, adviceDismissed: entry.adviceDismissed)
            }, templateID: session.templateID, cycleWeek: session.cycleWeek
        )
    }
}

private extension Exercise {
    /// Une valeur absente de la sauvegarde n'efface pas celle notée dans l'app.
    func apply(_ data: Backup.ExerciseData) {
        note = data.note ?? note
        seat = data.seat ?? seat
        backrest = data.backrest ?? backrest
        handle = data.handle ?? handle
        pulley = data.pulley ?? pulley
        machineID = data.machineID ?? machineID
        progression = data.progression ?? progression
        preference = data.preference ?? preference
    }
}

@MainActor
extension Store {
    static func backup(from context: ModelContext, now: Date = .now) throws -> Backup {
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.key)]))
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt)]))
        let weights = try context.fetch(FetchDescriptor<BodyWeight>(sortBy: [SortDescriptor(\.date)]))
        return Backup(
            createdAt: now,
            exercises: exercises.map {
                .init(key: $0.key, name: $0.name, muscles: $0.muscles, equipment: $0.equipment, increment: $0.increment,
                      note: $0.note, seat: $0.seat, backrest: $0.backrest, handle: $0.handle,
                      pulley: $0.pulley, machineID: $0.machineID, progression: $0.progression,
                      preference: $0.preference)
            },
            templates: templates.map { template in
                .init(name: template.name, weekdays: template.weekdays, position: template.position,
                      items: template.ordered.compactMap { item in
                          item.exercise.map {
                              .init(exercise: $0.key, position: item.position, sets: item.sets, repMin: item.repMin,
                                    repMax: item.repMax, restSeconds: item.restSeconds,
                                    supersetGroup: item.supersetGroup, kind: item.kind)
                          }
                      }, uid: template.uid, program: template.program?.uid)
            },
            // Une séance en cours n'est pas sauvegardée.
            sessions: sessions.compactMap(Backup.SessionData.init),
            weights: weights.map { .init(date: $0.date, kg: $0.kg, source: $0.source, healthUUID: $0.healthUUID) },
            goals: try context.fetch(FetchDescriptor<MuscleGoal>(sortBy: [SortDescriptor(\.muscle)]))
                .map { .init(muscle: $0.muscle, minimum: $0.minimum, maximum: $0.maximum) },
            plannedDays: try context.fetch(FetchDescriptor<PlannedDay>(sortBy: [SortDescriptor(\.day)]))
                .map { .init(day: $0.day, workout: $0.workout) },
            programs: try context.fetch(FetchDescriptor<Program>(sortBy: [SortDescriptor(\.position)])).map {
                .init(uid: $0.uid, name: $0.name, position: $0.position, isActive: $0.isActive,
                      isArchived: $0.isArchived, cycle: $0.cycle.isEmpty ? nil : $0.cycle, cycleStart: $0.cycleStart)
            },
            equipment: Equipment.selected.sorted(),
            preferences: Preferences.current(),
            // Une corbeille abîmée ne doit pas empêcher de sauvegarder le reste.
            trash: try? Trash.shared.entries(),
            profile: try nutritionProfile(context).map(Backup.ProfileData.init),
            foods: try context.fetch(FetchDescriptor<Food>(sortBy: [SortDescriptor(\.name)])).map(Backup.FoodData.init),
            meals: try context.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.createdAt)]))
                .map(Backup.MealData.init)
        )
    }

    /// Le carnet et les pesées sont fusionnés sans doublon ; les programmes et les réglages
    /// des exercices sont remplacés par ceux de la sauvegarde. Tout ou rien.
    @discardableResult
    static func restore(
        _ backup: Backup, into context: ModelContext,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> Backup.Summary {
        // Ce qui attend encore d'être écrit ne doit pas partir avec l'annulation.
        try context.save()
        do {
            let summary = try apply(backup, to: context)
            try save(context)
            if let equipment = backup.equipment { Equipment.selected = Set(equipment) }
            if let preferences = backup.preferences { Preferences.apply(preferences) }
            // La base est déjà restaurée : un échec ici se signale sans l'annuler.
            if let trash = backup.trash, !trash.isEmpty {
                do { try Trash.shared.merge(trash) }
                catch { SaveErrors.shared.message = "Corbeille non reprise : \(error.localizedDescription)" }
            }
            return summary
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func apply(_ backup: Backup, to context: ModelContext) throws -> Backup.Summary {
        var exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.key, $0) })
        for data in backup.exercises {
            if let found = exercises[data.key] {
                found.name = data.name
                found.muscles = data.muscles
                found.equipment = data.equipment
                found.increment = data.increment
                found.apply(data)
            } else {
                let exercise = Exercise(key: data.key, name: data.name, muscles: data.muscles,
                                        equipment: data.equipment, increment: data.increment)
                context.insert(exercise)
                exercise.apply(data)
                exercises[data.key] = exercise
            }
        }

        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) { context.delete(template) }
        // Aucune écriture avant la fin : les programmes connus sont mis à jour sur place,
        // car en recréer un avec le même identifiant unique obligerait à enregistrer entre les deux.
        var existing = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Program>()).map { ($0.uid, $0) })
        var programs: [UUID: Program] = [:]
        for data in backup.programs ?? [] {
            let program: Program
            if let found = existing.removeValue(forKey: data.uid) {
                program = found
                program.name = data.name
                program.position = data.position
            } else {
                program = Program(uid: data.uid, name: data.name, position: data.position)
                context.insert(program)
            }
            program.isActive = data.isActive
            program.isArchived = data.isArchived
            program.cycle = data.cycle ?? []
            program.cycleStart = data.cycleStart
            programs[data.uid] = program
        }
        for program in existing.values { context.delete(program) }
        for data in backup.templates {
            let template = WorkoutTemplate(name: data.name, weekdays: data.weekdays, position: data.position)
            context.insert(template)
            template.uid = data.uid
            template.program = data.program.flatMap { programs[$0] }
            for value in data.items {
                let item = TemplateExercise(position: value.position, sets: value.sets, repMin: value.repMin,
                                            repMax: value.repMax, restSeconds: value.restSeconds,
                                            supersetGroup: value.supersetGroup)
                context.insert(item)
                item.kind = value.kind
                item.exercise = exercises[value.exercise]
                item.template = template
            }
        }

        // Comme les programmes, objectifs et planning viennent de la sauvegarde. Une ancienne n'y touche pas.
        for data in backup.goals ?? [] { try setGoal(data.muscle, Goal(minimum: data.minimum, maximum: data.maximum), in: context) }
        for data in backup.plannedDays ?? [] { try setPlan(data.day, workout: data.workout, in: context) }

        try ensureProgram(context, save: false)
        try applyNutrition(backup, to: context)

        var summary = Backup.Summary()
        var starts = Set(try context.fetch(FetchDescriptor<WorkoutSession>()).map(\.startedAt))
        for data in backup.sessions where starts.insert(data.startedAt).inserted {
            insert(data, exercises: exercises, in: context)
            summary.sessions += 1
        }

        let weights = try context.fetch(FetchDescriptor<BodyWeight>())
        var known = weights.map { (date: $0.date, kg: $0.kg) }
        var ids = Set(weights.compactMap(\.healthUUID))
        for data in backup.weights {
            // Même échantillon Santé, ou même valeur au même instant.
            if let id = data.healthUUID, ids.contains(id) { continue }
            if known.contains(where: { abs($0.date.timeIntervalSince(data.date)) < 1 && $0.kg == data.kg }) { continue }
            let weight = BodyWeight(date: data.date, kg: data.kg, source: data.source)
            context.insert(weight)
            weight.healthUUID = data.healthUUID
            data.healthUUID.map { _ = ids.insert($0) }
            known.append((data.date, data.kg))
            summary.weights += 1
        }
        return summary
    }

    static func insert(_ data: Backup.SessionData, exercises: [String: Exercise], in context: ModelContext) {
        let session = WorkoutSession(startedAt: data.startedAt, name: data.name, isDeload: data.isDeload)
        context.insert(session)
        session.endedAt = data.endedAt
        session.feeling = data.feeling
        session.note = data.note
        session.templateID = data.templateID
        session.cycleWeek = data.cycleWeek
        for value in data.entries {
            let entry = SessionExercise(position: value.position, supersetGroup: value.supersetGroup,
                                        repMin: value.repMin, repMax: value.repMax,
                                        restSeconds: value.restSeconds)
            context.insert(entry)
            entry.cycleLoad = value.cycleLoad ?? 0
            entry.adviceDismissed = value.adviceDismissed ?? false
            entry.plannedSets = value.plannedSets
            entry.exercise = value.exercise.flatMap { exercises[$0] }
            entry.session = session
            for row in value.sets {
                let set = SetEntry(position: row.position, weight: row.weight, reps: row.reps)
                context.insert(set)
                set.difficulty = row.difficulty
                set.muscleFailure = row.muscleFailure
                set.completedAt = row.completedAt
                set.isWarmup = row.isWarmup ?? false
                set.rir = row.rir
                set.kind = row.kind
                set.sessionExercise = entry
            }
        }
    }

    /// Une ligne par série faite, pour un tableur réglé en français (« ; » et virgule décimale).
    static func performanceCSV(from context: ModelContext) throws -> String {
        func field(_ text: String) -> String { "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\"" }
        let day = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        var lines = ["date;seance;exercice;serie;charge_kg;reps;decharge;difficulte;echec_musculaire;echauffement;rir;type"]
        let backup = try backup(from: context)
        let names = Dictionary(uniqueKeysWithValues: backup.exercises.map { ($0.key, $0.name) })
        for session in backup.sessions {
            for entry in session.entries {
                // Échauffements et séries de travail sont numérotés séparément.
                var ranks = [false: 0, true: 0]
                for set in entry.sets where set.completedAt != nil {
                    let warmup = set.isWarmup == true
                    ranks[warmup, default: 0] += 1
                    let weight = set.weight.map { "\($0)".replacingOccurrences(of: ".", with: ",") } ?? ""
                    lines.append([
                        session.startedAt.formatted(day), field(session.name),
                        field(entry.exercise.flatMap { names[$0] } ?? ""), "\(ranks[warmup] ?? 1)", weight,
                        "\(set.reps)", session.isDeload ? "oui" : "non",
                        set.difficulty ?? "", set.muscleFailure.map { $0 ? "oui" : "non" } ?? "",
                        warmup ? "oui" : "non", set.rir.map(String.init) ?? "",
                        set.kind.flatMap(SetKind.init)?.label ?? "",
                    ].joined(separator: ";"))
                }
            }
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
