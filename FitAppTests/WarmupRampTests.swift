import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite(.serialized) struct WarmupRampTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    /// Premier exercice de Push : développé couché barre, palier de 2,5 kg.
    private func entry(weight: Double?) throws -> SessionExercise {
        let template = try #require(try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)])).first)
        let entry = Store.startSession(from: template, deload: false, in: context).ordered[0]
        for set in entry.sets { set.weight = weight }
        return entry
    }

    private func warmups(_ entry: SessionExercise) -> [SetEntry] { entry.ordered.filter(\.isWarmup) }

    @Test func laMonteeSuitLaChargeDeTravail() throws {
        let entry = try entry(weight: 80)
        let planned = entry.plannedSets
        Store.rampUp(entry, in: context)
        #expect(warmups(entry).map(\.weight) == [30, 47.5, 62.5])
        #expect(warmups(entry).map(\.reps) == [8, 5, 3])
        #expect(warmups(entry).map(\.position) == [-3, -2, -1])
        #expect(entry.plannedSets == planned)
        // La relancer remplace la montée, sans l'empiler.
        for set in entry.workSets { set.weight = 100 }
        Store.rampUp(entry, in: context)
        #expect(warmups(entry).map(\.weight) == [40, 60, 80])
    }

    @Test func jamaisSousLaBarreNiDeuxFoisLeMemePalier() throws {
        let entry = try entry(weight: 30)
        Store.rampUp(entry, in: context)
        #expect(warmups(entry).map(\.weight) == [20, 22.5])
    }

    @Test func rienSansChargeNiApresUneSerieFaite() throws {
        let unknown = try entry(weight: nil)
        #expect(!Store.canRampUp(unknown))
        let started = try entry(weight: 80)
        started.workSets[0].completedAt = .now
        Store.rampUp(started, in: context)
        #expect(warmups(started).isEmpty)
    }

    @Test func laBarreAVideSeuleNAPasDeMontee() throws {
        let entry = try entry(weight: 20)
        Store.rampUp(entry, in: context)
        #expect(warmups(entry).isEmpty)
    }
}
