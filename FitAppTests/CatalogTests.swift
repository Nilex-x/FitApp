import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct CatalogTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    @Test func chaqueExerciceDuProgrammeASaFiche() throws {
        #expect(Catalog.entries.count > 800)
        for seed in SeedProgram.workouts.flatMap(\.exercises) {
            let sheet = try #require(Catalog.french[seed.key], "\(seed.key) sans traduction")
            let entry = try #require(Catalog.entry(forKey: seed.key), "\(sheet.catalog) introuvable")
            #expect(!sheet.steps.isEmpty)
            #expect(entry.images > 0)
            #expect(entry.image(0) != nil)
        }
    }

    @Test func ajoutDepuisLaBibliothequeSansDoublon() throws {
        let bench = try #require(Catalog.byID["Barbell_Bench_Press_-_Medium_Grip"])
        #expect(try Store.exercise(for: bench, in: context).key == "developpe-couche-barre")

        let other = try #require(Catalog.byID["Face_Pull"])
        let first = try Store.exercise(for: other, in: context)
        #expect(try Store.exercise(for: other, in: context) === first)
        #expect(first.key == "lib-Face_Pull")
        #expect(Catalog.entry(forKey: first.key)?.id == "Face_Pull")
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 22)
    }

    @Test func volumeDeLaSemaineEtHistorique() throws {
        let push = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[0]
        let now = Date(timeIntervalSince1970: 10_000_000)
        let session = Store.startSession(from: push, deload: false, in: context, now: now)
        for set in session.ordered[0].sets { set.completedAt = now }
        try Store.finish(session, in: context, now: now)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let week = DateInterval(start: now - 3600, duration: 7 * 86_400)
        #expect(Store.weeklyVolume(sessions, week: week) == ["Pectoraux": 3, "Triceps": 1.5])
        #expect(Store.weeklyVolume(sessions, week: DateInterval(start: now + 3600, duration: 3600)).isEmpty)
        #expect(Store.history(of: session.ordered[0].exercise!).count == 1)
    }
}

@MainActor @Suite struct HealthImportTests {
    @Test func peseesImporteesUneSeuleFois() throws {
        let container = try Store.makeContainer(inMemory: true)
        let context = container.mainContext
        let samples = [(date: Date(timeIntervalSince1970: 0), kg: 70.0), (date: Date(timeIntervalSince1970: 86_400), kg: 70.2)]
        HealthService.merge(samples, into: context)
        HealthService.merge(samples, into: context)
        #expect(try context.fetchCount(FetchDescriptor<BodyWeight>()) == 2)
    }
}
