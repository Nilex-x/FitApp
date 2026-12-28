import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite(.serialized) struct SafetyTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func finished(at time: TimeInterval) throws -> WorkoutSession {
        let template = try #require(try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)])).first)
        let start = Date(timeIntervalSince1970: time)
        let session = Store.startSession(from: template, deload: false, in: context, now: start)
        for set in session.ordered[0].workSets {
            set.weight = 60
            set.reps = 8
            set.completedAt = start
        }
        try Store.finish(session, in: context, now: start + 3600)
        return session
    }

    private func count() throws -> Int { try context.fetchCount(FetchDescriptor<WorkoutSession>()) }

    @Test func laCorbeilleRendLaSeanceEntiereSansDoublon() throws {
        let trash = Trash(file: folder.appending(path: "trash.json"))
        try trash.move(finished(at: 1000), in: context, now: .now)
        #expect(try count() == 0)
        let entry = try #require(try trash.entries().first)
        try trash.restore(entry, in: context)
        try trash.restore(entry, in: context)
        #expect(try count() == 1 && trash.entries().isEmpty)
        let session = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(session.ordered[0].done.map(\.weight) == [60, 60, 60])
        try trash.move(session, in: context, now: .now - 31 * 86_400)
        #expect(try trash.entries().isEmpty)
    }

    @Test func uneCorbeilleAbimeeNeSupprimeRien() throws {
        let trash = Trash(file: folder.appending(path: "trash.json"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("abîmé".utf8).write(to: trash.file)
        let session = try finished(at: 1000)
        #expect(throws: (any Error).self) { try trash.move(session, in: context) }
        #expect(try count() == 1)
    }

    @Test func corrigerNeVidePasUneSeance() throws {
        let session = try finished(at: 1000)
        let sets = session.ordered[0].workSets
        var values = sets.map { SetCorrection(id: $0.persistentModelID, weight: $0.weight, reps: $0.reps) }
        values[0].weight = 62.5
        values[1].removed = true
        try Store.correct(session, sets: values, note: "corrigée", feeling: "dur", in: context)
        #expect(session.ordered[0].done.map(\.weight) == [62.5, 60])
        #expect(session.note == "corrigée" && session.feeling == "dur")
        let all = session.ordered[0].workSets.map { SetCorrection(id: $0.persistentModelID, reps: 1, removed: true) }
        #expect(throws: (any Error).self) { try Store.correct(session, sets: all, note: "", feeling: nil, in: context) }
        #expect(session.ordered[0].done.count == 2)
    }

    @Test func apercuPuisRestaurationEtCopiesLimitees() throws {
        _ = try finished(at: 1000)
        let copies = LocalBackups(folder: folder.appending(path: "backups"))
        for index in 0..<12 { try copies.save(context, reason: "Essai", now: Date(timeIntervalSince1970: Double(10_000 + index))) }
        #expect(copies.copies().count == LocalBackups.limit)
        let newest = try #require(copies.copies().first)
        #expect(newest.reason == "Essai" && newest.backup.createdAt == Date(timeIntervalSince1970: 10_011))

        _ = try finished(at: 5000)
        let preview = try Store.preview(newest.backup, in: context)
        #expect(preview.newSessions == 0 && preview.knownSessions == 1 && preview.updatedExercises == 21)
        #expect(try count() == 2)
    }

    @Test func lesPreferencesSuiventLaSauvegarde() throws {
        let source = try #require(UserDefaults(suiteName: UUID().uuidString))
        source.set(true, forKey: "quickEntry")
        source.set(7, forKey: "backupEvery")
        source.set("x", forKey: "healthEnabled")
        let values = Preferences.current(source)
        let target = try #require(UserDefaults(suiteName: UUID().uuidString))
        Preferences.apply(values, to: target)
        #expect(target.bool(forKey: "quickEntry") && target.integer(forKey: "backupEvery") == 7)
        #expect(target.object(forKey: "healthEnabled") == nil)
    }

    @Test func unEnvoiSanteEchoueSeReessaieUneSeuleFois() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        struct Refused: Error {}
        var fail = true
        var ids: [String] = []
        let health = HealthSync(defaults: defaults) { id, _, _ in
            ids.append(id)
            if fail { throw Refused() }
        }
        let start = Date(timeIntervalSince1970: 1000)
        await health.send(name: "Push", start: start, end: start + 60)
        #expect(health.entry(start: start)?.state == .failed)
        fail = false
        await health.retry(try #require(health.entry(start: start)))
        await health.retry(try #require(health.entry(start: start)))
        #expect(ids.count == 2 && Set(ids).count == 1)
        #expect(HealthSync(defaults: defaults).entry(start: start)?.state == .written)
    }
}
