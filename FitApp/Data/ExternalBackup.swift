import Foundation
import SwiftData
import UIKit

/// Copie automatique dans un dossier choisi dans Fichiers (iCloud Drive, par exemple) :
/// elle survit à la suppression de l'app et à la perte du téléphone.
@MainActor
struct ExternalBackup {
    /// Nombre de jours gardés.
    nonisolated static let limit = 30
    static let folderKey = "externalBackupFolder", nameKey = "externalBackupName"
    static let dateKey = "externalBackupDate", errorKey = "externalBackupError", idKey = "externalBackupID"
    static var shared: ExternalBackup { ExternalBackup(defaults: .standard) }
    let defaults: UserDefaults

    /// L'accès au dossier est gardé d'un lancement à l'autre par un signet.
    func choose(_ folder: URL) throws {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        defaults.set(try folder.bookmarkData(), forKey: Self.folderKey)
        defaults.set(folder.lastPathComponent, forKey: Self.nameKey)
        defaults.removeObject(forKey: Self.dateKey)
        defaults.removeObject(forKey: Self.errorKey)
    }

    func disable() {
        for key in [Self.folderKey, Self.nameKey, Self.dateKey, Self.errorKey] { defaults.removeObject(forKey: key) }
    }

    /// Ne fait rien sans dossier choisi. Un échec est noté, il ne bloque jamais l'action en cours.
    func run(_ context: ModelContext, now: Date = .now, timeZone: TimeZone = .current) async {
        guard let bookmark = defaults.data(forKey: Self.folderKey) else { return }
        do {
            let backup = try Store.backup(from: context, now: now)
            // Une app fraîchement réinstallée n'a encore rien qui vaille une copie.
            guard !backup.sessions.isEmpty || !backup.weights.isEmpty || !(backup.meals ?? []).isEmpty else { return }
            var stale = false
            let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
            let data = try backup.encoded()
            let prefix = "FitApp-auto-\(installID)-"
            // Le jour de l'iPhone, pas le jour UTC : après minuit, la copie de la veille reste.
            let day = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()
            let name = prefix + now.formatted(day) + ".json"
            // iCloud peut faire attendre l'écriture : elle se fait hors du fil principal.
            let renewed = try await Task.detached {
                let scoped = folder.startAccessingSecurityScopedResource()
                defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
                try Self.write(data, named: name, prefix: prefix, in: folder)
                return stale ? try folder.bookmarkData() : nil
            }.value
            if let renewed { defaults.set(renewed, forKey: Self.folderKey) }
            defaults.set(now.timeIntervalSince1970, forKey: Self.dateKey)
            defaults.set(now.timeIntervalSince1970, forKey: "lastBackup")
            defaults.removeObject(forKey: Self.errorKey)
        } catch {
            defaults.set(error.localizedDescription, forKey: Self.errorKey)
        }
    }

    /// iOS laisse quelques secondes pour finir après la sortie de l'app.
    func runInBackground(_ context: ModelContext) {
        var task = UIBackgroundTaskIdentifier.invalid
        // Rendue une seule fois, à la fin de la copie ou quand iOS coupe le délai.
        let end = { @MainActor in
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask { MainActor.assumeIsolated { end() } }
        Task {
            await run(context)
            end()
        }
    }

    /// Propre à cette installation : une réinstallation n'écrase pas les copies précédentes.
    private var installID: String {
        if let id = defaults.string(forKey: Self.idKey) { return id }
        let id = String(UUID().uuidString.prefix(6))
        defaults.set(id, forKey: Self.idKey)
        return id
    }

    private nonisolated static func write(_ data: Data, named name: String, prefix: String, in folder: URL) throws {
        var coordination: NSError?
        var result: Result<Void, any Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: folder.appending(path: name), options: .forReplacing,
                                       error: &coordination) { url in
            result = Result { try data.write(to: url, options: .atomic) }
        }
        if let coordination { throw coordination }
        try result.get()
        // Le ménage ne touche qu'aux fichiers de cette installation ; son échec n'annule pas la copie.
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let own = files.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in own.dropFirst(limit) {
            NSFileCoordinator().coordinate(writingItemAt: old, options: .forDeleting, error: nil) {
                try? FileManager.default.removeItem(at: $0)
            }
        }
    }
}
