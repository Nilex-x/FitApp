import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct BackupTests {
    private func seeded() throws -> ModelContainer {
        let container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
        return container
    }

    /// Une séance avec deux séries faites, une pesée et un programme modifié.
    private func filled() throws -> ModelContainer {
        let container = try seeded()
        let context = container.mainContext
        let push = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[0]
        push.name = "Push modifié"
        let session = Store.startSession(from: push, deload: false, in: context, now: Date(timeIntervalSince1970: 1000.5))
        for set in session.ordered[0].ordered.prefix(2) {
            set.weight = 62.5
            set.difficulty = "Difficile"
            set.muscleFailure = true
            set.completedAt = .now
        }
        try Store.finish(session, in: context)
        context.insert(BodyWeight(date: Date(timeIntervalSince1970: 0), kg: 70, source: "manual"))
        try context.save()
        return container
    }

    @Test func restaurationSurUneAppNeuvePuisSansDoublon() throws {
        let source = try filled()
        let backup = try Backup.decode(Store.backup(from: source.mainContext).encoded())

        let target = try seeded()
        let context = target.mainContext
        #expect(try Store.restore(backup, into: context) == .init(sessions: 1, weights: 1))
        #expect(try Store.restore(backup, into: context) == .init(sessions: 0, weights: 0))

        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))
        #expect(templates.map(\.name) == ["Push modifié", "Pull", "Legs"])
        #expect(templates.map { $0.ordered.count } == [6, 9, 6])
        #expect(try context.fetchCount(FetchDescriptor<TemplateExercise>()) == 21)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 21)
        let session = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(session.ordered[0].done.map(\.weight) == [62.5, 62.5])
        #expect(session.ordered[0].plannedSets == 3)
        #expect(session.ordered[0].ordered.first?.difficulty == "Difficile")
        #expect(session.ordered[0].ordered.first?.muscleFailure == true)
    }

    @Test func fichierEtrangerOuHorsLimitesRefuse() throws {
        #expect(throws: Backup.Failure.unreadable) { try Backup.decode(Data("{}".utf8)) }
        #expect(throws: Backup.Failure.newerVersion) { try Backup.decode(Data(#"{"version": 99}"#.utf8)) }
        let container = try filled()
        var backup = try Store.backup(from: container.mainContext)
        backup.templates[0].items[0].repMax = 0
        #expect(throws: Backup.Failure.self) { try Backup.decode(backup.encoded()) }
    }

    @Test func csvUneLigneParSerieFaite() throws {
        let container = try filled()
        let lines = try Store.performanceCSV(from: container.mainContext).split(separator: "\r\n")
        #expect(lines.count == 3)
        #expect(lines[1].hasSuffix(#""Push modifié";"Développé couché barre";1;62,5;6;non;Difficile;oui;non;;"#))
    }
}

extension BackupTests {
    @Test func lectureSauvegardeV1() throws {
        let container = try filled()
        var backup = try Store.backup(from: container.mainContext)
        backup.version = 1
        for index in backup.sessions[0].entries[0].sets.indices {
            backup.sessions[0].entries[0].sets[index].difficulty = nil
            backup.sessions[0].entries[0].sets[index].muscleFailure = nil
        }
        let decoded = try Backup.decode(backup.encoded())
        let set = try #require(decoded.sessions.first?.entries.first?.sets.first)
        #expect(set.reps == 6 && set.difficulty == nil && set.muscleFailure == nil)
    }
}
