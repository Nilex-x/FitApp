import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct NutritionStoreTests {
    private func seeded() throws -> ModelContainer {
        let container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
        return container
    }

    private func food(_ name: String, in context: ModelContext) throws -> Food {
        try #require(try context.fetch(FetchDescriptor<Food>()).first { $0.name == name })
    }

    @Test func lesAlimentsNeSontPrechargesQuUneFois() throws {
        let container = try seeded()
        let context = container.mainContext
        try Store.seedIfNeeded(context)
        #expect(try context.fetchCount(FetchDescriptor<Food>()) == SeedFood.all.count)
    }

    @Test func leJournalGardeSesValeursEtSeReprend() throws {
        let container = try seeded()
        let context = container.mainContext
        let rice = try food("Riz cru", in: context)
        Store.log(rice, quantity: 150, day: 20261229, meal: 2, in: context)
        rice.kcal = 1
        let previous = Store.previousMeal(2, before: 20261230, in: context)
        #expect(abs(previous.total.kcal - 531) < 0.001)
        #expect(Store.previousMeal(1, before: 20261230, in: context).isEmpty)
        Store.copy(previous, to: 20261230, in: context)
        #expect(try context.fetchCount(FetchDescriptor<FoodEntry>()) == 2)
    }

    @Test func profilEtJournalSontSauvegardesPuisRestauresSansDoublon() throws {
        let sourceContainer = try seeded()
        let source = sourceContainer.mainContext
        source.insert(NutritionProfile(weightKg: 88, bodyFat: 0.2, activity: 1.55, surplus: 0.05, deficit: 0.1,
                                       proteinPerKg: 1.7, fatPerKg: 0.8, goal: "cut", followsWeighIns: false))
        Store.log(try food("Banane", in: source), quantity: 100, day: 20261230, meal: 1, in: source)
        let backup = try Backup.decode(Store.backup(from: source).encoded())

        let targetContainer = try seeded()
        let target = targetContainer.mainContext
        #expect(try Store.preview(backup, in: target).newMeals == 1)
        try Store.restore(backup, into: target)
        try Store.restore(backup, into: target)
        #expect(try Store.nutritionProfile(target)?.goal == "cut")
        #expect(try target.fetchCount(FetchDescriptor<NutritionProfile>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<FoodEntry>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<Food>()) == SeedFood.all.count)
    }

    @Test func uneBaseV8SurDisqueGardeSesDonneesEtRecoitLaNutrition() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v8.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV8.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            context.insert(SchemaV8.Exercise(key: "squat", name: "Squat", muscles: [], equipment: "Barre",
                                             increment: 2.5))
            try context.save()
        }
        let container = try Store.makeContainer(url: url)
        let context = container.mainContext
        try Store.seedIfNeeded(context)
        #expect(try context.fetch(FetchDescriptor<Exercise>()).map(\.name) == ["Squat"])
        #expect(try context.fetchCount(FetchDescriptor<Food>()) == SeedFood.all.count)
        #expect(try Store.nutritionProfile(context) == nil)
    }
}
