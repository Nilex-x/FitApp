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
            #expect(entry.imageURL(0) != nil)
        }
    }

    @Test func vignetteReduiteEtMiseEnCache() async throws {
        let url = try #require(Catalog.byID["Face_Pull"]?.imageURL(0))
        let image = try #require(await ImageCache.load(url, maxPixel: 180))
        #expect(max(image.size.width, image.size.height) <= 180)
        #expect(ImageCache.cached(url, maxPixel: 180) === image)
        #expect(ImageCache.cached(url, maxPixel: 1200) == nil)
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
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
    }

    private func sample(_ day: Double, _ kg: Double) -> HealthService.WeightSample {
        .init(id: UUID(), date: Date(timeIntervalSince1970: day * 86_400), kg: kg)
    }

    private func weights() throws -> [Double] {
        try context.fetch(FetchDescriptor<BodyWeight>(sortBy: [SortDescriptor(\.date)])).map(\.kg)
    }

    @Test func peseesImporteesUneSeuleFois() throws {
        let samples = [sample(0, 70), sample(1, 70.2)]
        HealthService.merge(samples, into: context)
        HealthService.merge(samples, into: context)
        #expect(try weights() == [70, 70.2])
    }

    @Test func correctionEtSuppressionDansSanteSuivies() throws {
        let first = sample(0, 70), second = sample(1, 70.2)
        HealthService.merge([first, second], into: context)
        // Corrigée : ancienne supprimée, nouvelle ajoutée à la même date.
        HealthService.merge([sample(0, 71)], deleted: [first.id], into: context)
        #expect(try weights() == [71, 70.2])
        HealthService.merge([], deleted: [second.id], into: context)
        #expect(try weights() == [71])
    }

    @Test func anciennesPeseesRattacheesEtSaisiesManuellesGardees() throws {
        context.insert(BodyWeight(date: Date(timeIntervalSince1970: 0), kg: 70, source: "health"))
        context.insert(BodyWeight(date: Date(timeIntervalSince1970: 86_400), kg: 72, source: "manual"))
        let old = sample(0, 70), manual = sample(1, 72.1)
        HealthService.merge([old, manual], into: context)
        #expect(try weights() == [70, 72])
        HealthService.merge([], deleted: [old.id, manual.id], into: context)
        #expect(try weights() == [72])
    }

    @Test func ancienneValeurCorrigeeDansSanteAvantLaMiseAJour() throws {
        context.insert(BodyWeight(date: Date(timeIntervalSince1970: 0), kg: 70, source: "health"))
        HealthService.merge([sample(0, 71)], into: context)
        #expect(try weights() == [71])
    }
}
