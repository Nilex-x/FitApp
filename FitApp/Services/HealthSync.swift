import Foundation
import Observation

/// Ce qu'est devenue chaque séance envoyée à Santé. Propre à cet iPhone.
@MainActor @Observable
final class HealthSync {
    static let shared = HealthSync()
    private static let key = "healthWrites"

    enum State: String, Codable {
        /// Aussi l'état d'un envoi interrompu par la fermeture de l'app.
        case pending, written, failed
    }

    struct Entry: Codable, Identifiable, Equatable {
        var name: String
        var start, end: Date
        var state = State.pending
        var message: String?
        var id: String { "fitapp-\(start.timeIntervalSince1970)" }
    }

    enum Failure: LocalizedError {
        case notAuthorized
        var errorDescription: String? { "Autorise FitApp à écrire les entraînements : Santé > profil > Apps > FitApp." }
    }

    /// La plus récente d'abord.
    private(set) var entries: [Entry]
    private var sending: Set<String> = []
    private let defaults: UserDefaults
    private let write: (String, Date, Date) async throws -> Void

    init(defaults: UserDefaults = .standard,
         write: @escaping (String, Date, Date) async throws -> Void = HealthService.writeWorkout) {
        self.defaults = defaults
        self.write = write
        entries = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func entry(start: Date) -> Entry? { entries.first { $0.start == start } }
    func isSending(_ entry: Entry) -> Bool { sending.contains(entry.id) }

    func send(name: String, start: Date, end: Date) async {
        guard end > start else { return }
        var entry = entry(start: start) ?? Entry(name: name, start: start, end: end)
        // Déjà écrite, ou en route : rien à refaire.
        guard entry.state != .written, sending.insert(entry.id).inserted else { return }
        defer { sending.remove(entry.id) }
        entry.state = .pending
        entry.message = nil
        store(entry)
        do {
            try await write(entry.id, entry.start, entry.end)
            entry.state = .written
        } catch {
            entry.state = .failed
            entry.message = error.localizedDescription
        }
        store(entry)
    }

    func retry(_ entry: Entry) async { await send(name: entry.name, start: entry.start, end: entry.end) }

    private func store(_ entry: Entry) {
        entries = Array((entries.filter { $0.id != entry.id } + [entry]).sorted { $0.start > $1.start }.prefix(50))
        defaults.set(try? JSONEncoder().encode(entries), forKey: Self.key)
    }
}
