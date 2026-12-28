import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite(.serialized) struct ProgramTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func program() throws -> Program { try #require(try Store.programs(context).first { $0.isActive }) }
    private func push() throws -> WorkoutTemplate { try program().ordered[0] }

    private func finish(_ session: WorkoutSession, weight: Double, reps: Int) throws {
        for set in session.ordered[0].workSets {
            set.weight = weight
            set.reps = reps
            set.completedAt = session.startedAt
        }
        try Store.finish(session, in: context, now: session.startedAt + 3600)
    }

    @Test func leProgrammeDeDepartEstActifEtContientToutesLesSeances() throws {
        #expect(try Store.programs(context).count == 1)
        #expect(try program().templates.count == 3)
    }

    @Test func leCycleAjusteSansSeCumulerNiReecrireLePasse() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try finish(Store.startSession(from: push(), deload: false, in: context, now: start - 86_400 * 7),
                   weight: 100, reps: 6)
        let program = try program()
        program.cycle = [CycleWeek(), CycleWeek(sets: 1, reps: 1, load: 5)]
        program.cycleStart = start - 86_400 * 7
        let session = Store.startSession(from: try push(), deload: false, in: context, now: start)
        let entry = session.ordered[0]
        #expect(session.cycleWeek == 2 && entry.cycleLoad == 5)
        #expect(entry.sets.count == 4 && entry.repMin == 7)
        #expect(entry.ordered[0].weight == 105)
        try finish(session, weight: 105, reps: 7)
        // La référence reste 100 kg : la semaine suivante ne part pas de 105.
        #expect(Store.lastPerformance(of: try #require(entry.exercise)).sets.map(\.weight) == [100, 100, 100, 100])
        program.cycle = []
        #expect(session.ordered[0].done.map(\.weight) == [105, 105, 105, 105])
    }

    @Test func unDropsetSAjouteEtNeCompteQueDansLeVolume() throws {
        try push().ordered[0].kind = SetKind.dropset.rawValue
        try finish(Store.startSession(from: push(), deload: false, in: context, now: Date(timeIntervalSince1970: 1000)),
                   weight: 100, reps: 6)
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        #expect(entry.ordered.map(\.setKind) == [.normal, .normal, .normal, .dropset])
        #expect(entry.ordered.last?.weight == 80 && entry.plannedSets == 3)
        #expect(Store.lastPerformance(of: try #require(entry.exercise)).sets.count == 3)
    }

    @Test func dupliquerArchiverActiver() throws {
        let original = try program()
        let copy = try Store.duplicate(original, in: context)
        #expect(copy.ordered.map(\.name) == ["Push", "Pull", "Legs"] && !copy.isActive)
        Store.archive(original, true, in: context)
        #expect(!original.isArchived)
        Store.activate(copy, in: context)
        Store.archive(original, true, in: context)
        #expect(original.isArchived && copy.isActive)
        #expect(try context.fetch(FetchDescriptor<WorkoutTemplate>()).active.count == 3)
    }

    @Test func exporterPuisImporterSansNotesPersonnelles() throws {
        let exercise = try #require(try push().ordered[0].exercise)
        exercise.note = "secret"
        try push().ordered[0].kind = SetKind.amrap.rawValue
        let data = try Store.export(try program().ordered, name: "PPL", cycle: [CycleWeek(), CycleWeek(load: 5)])
        #expect(!String(decoding: data, as: UTF8.self).contains("secret"))

        let target = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(target.mainContext)
        try Store.importFile(try ProgramFile.decode(data), in: target.mainContext)
        let imported = try #require(try Store.programs(target.mainContext).last)
        #expect(imported.name == "PPL" && !imported.isActive && imported.cycle.count == 2)
        #expect(imported.ordered.map { $0.ordered.count } == [6, 9, 6])
        #expect(imported.ordered[0].ordered[0].kind == "amrap")
        #expect(try target.mainContext.fetchCount(FetchDescriptor<Exercise>()) == 21)
        #expect(throws: (any Error).self) { try ProgramFile.decode(Data("{}".utf8)) }
    }

    @Test func programmesCyclesEtTypesSurviventALaSauvegarde() throws {
        let original = try program()
        original.cycle = [CycleWeek(), CycleWeek(sets: -1)]
        original.cycleStart = Date(timeIntervalSince1970: 500)
        try Store.duplicate(original, in: context)
        try push().ordered[0].kind = SetKind.unilateral.rawValue
        try finish(Store.startSession(from: push(), deload: false, in: context), weight: 50, reps: 8)
        let backup = try Backup.decode(Store.backup(from: context).encoded())

        // Restaurer deux fois sur le même appareil ne duplique aucun programme.
        try Store.restore(backup, into: context)
        try Store.restore(backup, into: context)
        #expect(try Store.programs(context).map(\.name) == ["Programme principal", "Programme principal (copie)"])
        #expect(try program().templates.count == 3 && program().cycle == original.cycle)
        #expect(try push().ordered[0].kind == "unilateral")
        let session = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(session.ordered[0].done.first?.kind == .unilateral && session.cycleWeek != nil)

        var old = backup
        old.programs = nil
        for index in old.templates.indices { old.templates[index].program = nil }
        try Store.restore(old, into: context)
        #expect(try Store.programs(context).count == 1)
        #expect(try program().templates.count == old.templates.count)
    }

    @Test func uneRestaurationQuiEchoueNeSupprimeRien() throws {
        let original = try program()
        let empty = Backup(createdAt: .now, exercises: [], templates: [], sessions: [], weights: [], programs: [
            .init(uid: original.uid, name: "Autre", position: 0, isActive: true, isArchived: false),
        ])
        var old = empty
        old.programs = nil
        struct Full: Error {}
        for backup in [empty, old] {
            #expect(throws: Full.self) { try Store.restore(backup, into: context) { _ in throw Full() } }
            try context.save()
            #expect(try Store.programs(context).map(\.name) == ["Programme principal"])
            #expect(try program().templates.count == 3)
            #expect(try context.fetchCount(FetchDescriptor<TemplateExercise>()) == 21)
        }
    }

    @Test func seanceManqueeEtMateriel() throws {
        let calendar = Calendar.isoWeek
        let thursday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
        try Store.setPlan(20261229, workout: "Pull", in: context)
        let days = try context.fetch(FetchDescriptor<PlannedDay>())
        let templates = try program().ordered
        let missed = Store.missedSession(templates, days: days, sessions: [], dismissed: 0, now: thursday)
        #expect(missed?.template.name == "Pull" && missed?.day == 20261229)
        #expect(Store.missedSession(templates, days: days, sessions: [], dismissed: 20261229, now: thursday) == nil)
        #expect(Equipment.allows("Barre", selected: []))
        #expect(!Equipment.allows("Barre", selected: ["Haltères"]))
        #expect(Equipment.allows("Poids du corps", selected: ["Haltères"]))
    }
}
