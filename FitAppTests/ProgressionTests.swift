import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct ProgressionStoreTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func push() throws -> WorkoutTemplate {
        try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[0]
    }

    /// Une séance terminée où le premier exercice est fait en entier, à 60 kg × `reps`.
    @discardableResult
    private func done(reps: Int, at time: TimeInterval, warmup: Bool = false, deload: Bool = false) throws -> WorkoutSession {
        let session = Store.startSession(from: try push(), deload: deload, in: context,
                                         now: Date(timeIntervalSince1970: time))
        let entry = session.ordered[0]
        for set in entry.workSets {
            set.weight = 60
            set.reps = reps
            set.completedAt = session.startedAt
        }
        if warmup {
            Store.addWarmup(to: entry, in: context)
            entry.ordered[0].completedAt = session.startedAt
        }
        try Store.finish(session, in: context)
        return session
    }

    @Test func lEchauffementNeCompteNiDansLeConseilNiDansLHistorique() throws {
        try done(reps: 10, at: 1000, warmup: true)
        let exercise = try #require(try push().ordered[0].exercise)
        let previous = Store.lastPerformance(of: exercise)
        #expect(previous.sets.map(\.weight) == [60, 60, 60])
        #expect(Store.history(of: exercise).first?.sets.count == 3)
        let session = Store.startSession(from: try push(), deload: false, in: context)
        #expect(Store.recommendation(for: session.ordered[0], performed: previous).advice
                == .increase(weight: 62.5, reps: 6))
    }

    @Test func unEchauffementPasseDevantSansDecalerLesSeries() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        entry.ordered[0].weight = 60
        Store.addWarmup(to: entry, in: context)
        Store.addWarmup(to: entry, in: context)
        #expect(entry.ordered.map(\.position) == [-2, -1, 0, 1, 2])
        #expect(entry.ordered.map(\.weight).prefix(2) == [30, 30])
        #expect(entry.plannedSets == 3 && session.nextSet?.isWarmup == true)
        Store.removeWarmup(of: entry, in: context)
        // Charge légère : jamais 0 kg.
        let light = session.ordered[1]
        light.ordered[0].weight = 1
        Store.addWarmup(to: light, in: context)
        #expect(light.ordered[0].weight == 1)
        Store.apply(weight: 65, to: entry, in: context)
        #expect(entry.ordered.map(\.weight) == [30, 65, 65, 65])
    }

    @Test func serieAjouteeApresUnEchauffementSeulPuisRemplacement() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        Store.addWarmup(to: entry, in: context)
        Store.addWarmup(to: entry, in: context)
        entry.ordered[0].completedAt = .now
        Store.removeRemaining(of: entry, in: context)
        Store.addSet(to: entry, in: context)
        #expect(entry.workSets.map(\.position) == [0])
        Store.replace(entry, with: try #require(session.ordered[1].exercise), in: context)
        #expect(session.ordered[1].workSets.map(\.position) == [0])
    }

    @Test func remplacerUnExerciceDontLEchauffementResteAFaire() throws {
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let entry = session.ordered[0]
        let count = entry.sets.count
        Store.addWarmup(to: entry, in: context)
        Store.addWarmup(to: entry, in: context)
        let warmupReps = entry.ordered.filter(\.isWarmup).map(\.reps)
        let exercise = try #require(session.ordered[1].exercise)
        Store.replace(entry, with: exercise, in: context)
        #expect(entry.exercise === exercise)
        #expect(entry.ordered.map(\.position) == [-2, -1] + Array(0..<count))
        // La charge d'échauffement de l'ancien exercice est effacée, les reps sont gardées.
        #expect(entry.ordered.filter(\.isWarmup).map(\.weight) == [nil, nil])
        #expect(entry.ordered.filter(\.isWarmup).map(\.reps) == warmupReps)
    }

    @Test func changerLaFourchetteNeRejugePasLePasse() throws {
        try done(reps: 10, at: 1000)
        let item = try push().ordered[0]
        item.repMin = 10
        item.repMax = 15
        let session = Store.startSession(from: try push(), deload: false, in: context)
        let previous = Store.lastPerformance(of: try #require(item.exercise))
        #expect(Store.recommendation(for: session.ordered[0], performed: previous).advice
                == .increase(weight: 62.5, reps: 10))
    }

    @Test func laDechargeNeSertPasDeReference() throws {
        try done(reps: 10, at: 1000)
        try done(reps: 4, at: 2000, deload: true)
        let previous = Store.lastPerformance(of: try #require(try push().ordered[0].exercise))
        #expect(previous.date == Date(timeIntervalSince1970: 1000))
    }

    @Test func strategieRirEtEchauffementSurviventALaSauvegarde() throws {
        try done(reps: 8, at: 1000, warmup: true)
        let exercise = try #require(try push().ordered[0].exercise)
        exercise.progression = ProgressionStrategy.linear.rawValue
        let session = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        session.ordered[0].workSets[0].rir = 2
        try context.save()

        let target = try Store.makeContainer(inMemory: true)
        try Store.restore(try Backup.decode(Store.backup(from: context).encoded()), into: target.mainContext)
        let restored = try #require(try target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(restored.ordered[0].ordered.map(\.isWarmup) == [true, false, false, false])
        #expect(restored.ordered[0].workSets[0].rir == 2)
        #expect(restored.ordered[0].exercise?.strategy == .linear)
    }
}
