import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct SessionEditingTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func push() throws -> WorkoutTemplate {
        try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[0]
    }

    private func names(_ session: WorkoutSession) -> [String] {
        session.ordered.compactMap(\.exercise?.key)
    }

    @Test func modifierLaSeanceNeChangePasLeProgramme() throws {
        let template = try push()
        let before = template.ordered.map { [$0.position, $0.sets, $0.supersetGroup ?? -1] }
        let session = Store.startSession(from: template, deload: false, in: context)
        let first = session.ordered[0]
        Store.addSet(to: first, in: context)
        Store.postpone(first, in: context)
        Store.removeRemaining(of: session.ordered[0], in: context)
        Store.addExercise(try #require(first.exercise), to: session, in: context)
        #expect(template.ordered.map { [$0.position, $0.sets, $0.supersetGroup ?? -1] } == before)
        #expect(session.ordered.map(\.position) == Array(0..<session.exercises.count))
    }

    @Test func unSupersetSeDeplaceDUnBloc() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let a = session.ordered[0], b = session.ordered[1]
        a.supersetGroup = 99
        b.supersetGroup = 99
        let keys = names(session)
        Store.postpone(b, in: context)
        #expect(names(session) == Array(keys.dropFirst(2)) + Array(keys.prefix(2)))
        #expect(!Store.canPostpone(a))
        Store.removeRemaining(of: a, in: context)
        #expect(b.supersetGroup == nil)
    }

    @Test func lesSeriesValideesNeSontJamaisRetirees() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        entry.ordered[0].completedAt = .now
        Store.removeLastSet(of: entry, in: context)
        #expect(entry.sets.count == 2 && entry.plannedSets == 3)
        Store.removeRemaining(of: entry, in: context)
        #expect(entry.sets.count == 1 && entry.done.count == 1)
        #expect(session.exercises.contains { $0 === entry })
        #expect(session.lastCompletedSet === entry.ordered[0])
    }

    @Test func retirerOuAvancerUneSerieGardeLesTours() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        let (first, second, third) = (entry.ordered[0], entry.ordered[1], entry.ordered[2])
        third.weight = 70
        Store.advanceSet(third, in: context)
        #expect(entry.ordered.map { $0 === third } == [false, true, false])
        #expect(entry.ordered.map(\.position) == [0, 1, 2])
        // Comme après un remplacement : les séries restantes ne commencent pas au rang 0.
        first.completedAt = .now
        Store.removeLastSet(of: entry, in: context)
        #expect(entry.ordered.map(\.position) == [0, 1])
        #expect(entry.ordered.last === third && second.sessionExercise == nil)
    }

    @Test func retirerUneSerieNeRetireJamaisLExercice() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        for _ in 0..<3 { Store.removeLastSet(of: entry, in: context) }
        #expect(entry.sets.count == 1 && !Store.canRemoveSet(of: entry))
        #expect(session.exercises.contains { $0 === entry })
    }

    @Test func reglagesEtNotesSauvegardesEtConservesParUneAncienneSauvegarde() throws {
        let exercise = try #require(try push().ordered[0].exercise)
        exercise.seat = "4"
        exercise.note = "Coudes serrés"
        let session = Store.startSession(from: try push(), deload: false, in: context)
        session.note = "Bonne forme"
        session.ordered[0].ordered[0].completedAt = .now
        try Store.finish(session, in: context)
        let backup = try Backup.decode(Store.backup(from: context).encoded())

        let target = try Store.makeContainer(inMemory: true)
        try Store.restore(backup, into: target.mainContext)
        let restored = try #require(try target.mainContext.fetch(FetchDescriptor<Exercise>())
            .first { $0.key == exercise.key })
        #expect(restored.seat == "4" && restored.note == "Coudes serrés")
        #expect(try target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first?.note == "Bonne forme")

        var old = backup
        old.version = 2
        for index in old.exercises.indices {
            old.exercises[index].seat = nil
            old.exercises[index].note = nil
        }
        try Store.restore(old, into: target.mainContext)
        #expect(restored.seat == "4" && restored.note == "Coudes serrés")

        // Même en version 3, un champ vide n'efface rien.
        old.version = Backup.currentVersion
        try Store.restore(old, into: target.mainContext)
        #expect(restored.seat == "4" && restored.note == "Coudes serrés")
    }
}
