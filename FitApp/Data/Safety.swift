import Foundation
import SwiftData

/// Dossier des copies locales et de la corbeille. Les tests en ont un à part.
enum DataFolder {
    static var url: URL {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") || NSClassFromString("XCTestCase") != nil {
            return FileManager.default.temporaryDirectory.appending(path: "fitapp-test")
        }
        #endif
        return URL.applicationSupportDirectory.appending(path: "FitApp")
    }
}

/// Les préférences qui suivent une sauvegarde. Santé et les appareils Bluetooth restent sur l'iPhone.
enum Preferences {
    static let flags = ["quickEntry", "detailedRIR", "keepAwake"]
    static let numbers = ["deloadStart", "deloadSnooze", "missedDismissed", "backupEvery", "usualMinutes"]

    static func current(_ defaults: UserDefaults = .standard) -> [String: Double] {
        var result: [String: Double] = [:]
        for key in flags + numbers where defaults.object(forKey: key) != nil { result[key] = defaults.double(forKey: key) }
        return result
    }

    static func apply(_ values: [String: Double], to defaults: UserDefaults = .standard) {
        for (key, value) in values where value.isFinite {
            if flags.contains(key) { defaults.set(value != 0, forKey: key) }
            else if ["missedDismissed", "backupEvery", "usualMinutes"].contains(key) { defaults.set(Int(exactly: value.rounded()) ?? 0, forKey: key) }
            else if numbers.contains(key) { defaults.set(value, forKey: key) }
        }
    }
}

/// Copies de secours gardées dans l'app.
@MainActor
struct LocalBackups {
    static let limit = 10
    static var shared: LocalBackups { LocalBackups(folder: DataFolder.url.appending(path: "backups")) }
    let folder: URL

    struct Copy: Identifiable {
        var url: URL
        var backup: Backup
        var reason: String
        var id: URL { url }
    }

    /// Le nom porte la date et la raison : « 1700000000.000_Après séance.json ».
    func save(_ context: ModelContext, reason: String, now: Date = .now) throws {
        let data = try Store.backup(from: context, now: now).encoded()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = String(format: "%.3f", now.timeIntervalSince1970) + "_\(reason).json"
        try data.write(to: folder.appending(path: name), options: .atomic)
        for url in files().dropFirst(Self.limit) { try FileManager.default.removeItem(at: url) }
    }

    /// Une copie qui échoue se signale sans bloquer l'action en cours.
    func snapshot(_ context: ModelContext, reason: String) {
        do { try save(context, reason: reason) }
        catch { SaveErrors.shared.message = "Copie locale non faite : \(error.localizedDescription)" }
    }

    /// La plus récente d'abord. Un fichier illisible est ignoré.
    func copies() -> [Copy] {
        files().compactMap { url in
            guard let data = try? Data(contentsOf: url), let backup = try? Backup.decode(data) else { return nil }
            let reason = url.deletingPathExtension().lastPathComponent.split(separator: "_").dropFirst().joined(separator: "_")
            return Copy(url: url, backup: backup, reason: reason)
        }
    }

    private func files() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

/// Les séances supprimées, gardées 30 jours hors de la base : aucune statistique ne les voit.
@MainActor
struct Trash {
    static let days = 30
    static var shared: Trash { Trash(file: DataFolder.url.appending(path: "trash.json")) }
    let file: URL

    /// Un fichier abîmé lève une erreur plutôt que d'être écrasé.
    func entries(now: Date = .now) throws -> [Backup.TrashedSession] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([Backup.TrashedSession].self, from: Data(contentsOf: file))
            .filter { now.timeIntervalSince($0.deletedAt) < Double(Self.days) * 86_400 }
            .sorted { $0.deletedAt > $1.deletedAt }
    }

    func write(_ entries: [Backup.TrashedSession]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(entries).write(to: file, options: .atomic)
    }

    /// Les séances supprimées d'une sauvegarde rejoignent celles de l'appareil.
    func merge(_ others: [Backup.TrashedSession]) throws {
        var all = try entries()
        var known = Set(all.map(\.session.startedAt))
        all += others.filter { known.insert($0.session.startedAt).inserted }
        try write(all)
    }

    /// La copie est écrite avant la suppression : au pire la séance est aux deux endroits.
    func move(_ session: WorkoutSession, in context: ModelContext, now: Date = .now) throws {
        guard let data = Backup.SessionData(session) else { return }
        try context.save()
        let before = try entries(now: now)
        try write([.init(deletedAt: now, session: data)] + before.filter { $0.session.startedAt != data.startedAt })
        context.delete(session)
        do {
            try context.save()
        } catch {
            context.rollback()
            try? write(before)
            throw error
        }
    }

    func restore(_ entry: Backup.TrashedSession, in context: ModelContext) throws {
        try context.save()
        let start = entry.session.startedAt
        let exists = try context.fetchCount(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.startedAt == start }))
        if exists == 0 {
            let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.key, $0) })
            Store.insert(entry.session, exercises: exercises, in: context)
            do {
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
        }
        try remove(entry)
    }

    func remove(_ entry: Backup.TrashedSession) throws {
        try write(try entries().filter { $0.session.startedAt != entry.session.startedAt })
    }
}

/// Ce qu'une restauration changerait, calculé sans rien écrire.
struct RestorePreview: Equatable {
    var newSessions = 0, knownSessions = 0
    var newWeights = 0, knownWeights = 0
    var newExercises = 0, updatedExercises = 0
    var currentPrograms: [String] = [], filePrograms: [String] = []
    var currentTemplates = 0, fileTemplates = 0
    var newMeals = 0
}

@MainActor
extension Store {
    static func preview(_ backup: Backup, in context: ModelContext) throws -> RestorePreview {
        var result = RestorePreview()
        let starts = Set(try context.fetch(FetchDescriptor<WorkoutSession>()).map(\.startedAt))
        let fileStarts = Set(backup.sessions.map(\.startedAt))
        result.newSessions = fileStarts.subtracting(starts).count
        result.knownSessions = fileStarts.intersection(starts).count
        let weights = try context.fetch(FetchDescriptor<BodyWeight>())
        let ids = Set(weights.compactMap(\.healthUUID))
        for data in backup.weights {
            let known = data.healthUUID.map(ids.contains) == true
                || weights.contains { abs($0.date.timeIntervalSince(data.date)) < 1 && $0.kg == data.kg }
            if known { result.knownWeights += 1 } else { result.newWeights += 1 }
        }
        let keys = Set(try context.fetch(FetchDescriptor<Exercise>()).map(\.key))
        result.newExercises = backup.exercises.count { !keys.contains($0.key) }
        result.updatedExercises = backup.exercises.count - result.newExercises
        result.currentPrograms = try programs(context).map(\.name)
        result.filePrograms = backup.programs?.sorted { $0.position < $1.position }.map(\.name) ?? ["Programme principal"]
        result.currentTemplates = try context.fetchCount(FetchDescriptor<WorkoutTemplate>())
        result.fileTemplates = backup.templates.count
        let eaten = Set(try context.fetch(FetchDescriptor<FoodEntry>()).map(\.createdAt))
        result.newMeals = (backup.meals ?? []).count { !eaten.contains($0.createdAt) }
        return result
    }
}

/// Une série d'une séance terminée, en cours de correction.
struct SetCorrection: Identifiable {
    let id: PersistentIdentifier
    var weight: Double?
    var reps: Int
    var removed = false
}

@MainActor
extension Store {
    /// Corrige une séance terminée. Elle garde au moins une série.
    static func correct(
        _ session: WorkoutSession, sets corrections: [SetCorrection], note: String, feeling: String?,
        in context: ModelContext
    ) throws {
        let byID = Dictionary(uniqueKeysWithValues: corrections.map { ($0.id, $0) })
        let sets = session.exercises.flatMap(\.sets)
        guard sets.contains(where: { byID[$0.persistentModelID]?.removed != true }) else {
            throw Backup.Failure.invalid("il ne resterait aucune série ; mets plutôt la séance à la corbeille")
        }
        guard corrections.allSatisfy({ (0...1000).contains($0.reps) && ($0.weight.map { (0...1000).contains($0) } ?? true) }) else {
            throw Backup.Failure.invalid("charge ou répétitions hors limites")
        }
        try context.save()
        for set in sets {
            guard let value = byID[set.persistentModelID] else { continue }
            if value.removed {
                context.delete(set)
            } else {
                set.weight = value.weight
                set.reps = value.reps
            }
        }
        session.note = note.isEmpty ? nil : note
        session.feeling = feeling
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
