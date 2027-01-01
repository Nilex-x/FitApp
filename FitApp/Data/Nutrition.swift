import FitCore
import Foundation
import SwiftData

extension NutritionProfile {
    var nutritionGoal: NutritionGoal { NutritionGoal(rawValue: goal) ?? .bulk }

    /// `lastWeight` est la dernière pesée connue.
    func body(lastWeight: Double?) -> BodyProfile {
        BodyProfile(weightKg: followsWeighIns ? lastWeight ?? weightKg : weightKg, bodyFat: bodyFat,
                    activity: activity, surplus: surplus, deficit: deficit,
                    proteinPerKg: proteinPerKg, fatPerKg: fatPerKg)
    }
}

extension Food {
    var foodUnit: FoodUnit { FoodUnit(rawValue: unit) ?? .gram }
    var values: Macros { Macros(protein: protein, carbs: carbs, fat: fat, kcal: kcal) }
}

extension FoodEntry {
    var foodUnit: FoodUnit { FoodUnit(rawValue: unit) ?? .gram }
    var consumed: Macros {
        Macros(protein: protein, carbs: carbs, fat: fat, kcal: kcal).scaled(quantity: quantity, unit: foodUnit)
    }
}

extension Sequence where Element == FoodEntry {
    var total: Macros { reduce(Macros()) { $0 + $1.consumed } }
}

@MainActor
extension Store {
    /// Les trois repas du calculateur, plus une collation.
    static let meals = 1...4

    static func mealName(_ meal: Int) -> String { meal == 4 ? "Collation" : "Repas \(meal)" }

    static func seedFoodsIfNeeded(_ context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<Food>()) == 0 else { return }
        for seed in SeedFood.all {
            context.insert(Food(name: seed.name, unit: seed.unit.rawValue, protein: seed.values.protein,
                                carbs: seed.values.carbs, fat: seed.values.fat, kcal: seed.values.kcal))
        }
        try context.save()
    }

    static func nutritionProfile(_ context: ModelContext) throws -> NutritionProfile? {
        try context.fetch(FetchDescriptor<NutritionProfile>()).first
    }

    static func log(_ food: Food, quantity: Double, day: Int, meal: Int, in context: ModelContext,
                    now: Date = .now) {
        context.insert(FoodEntry(day: day, meal: meal, createdAt: now, name: food.name, unit: food.unit,
                                 quantity: quantity, protein: food.protein, carbs: food.carbs,
                                 fat: food.fat, kcal: food.kcal))
        context.saveReporting()
    }

    /// Le même repas, la dernière fois qu'il a été rempli avant ce jour.
    static func previousMeal(_ meal: Int, before day: Int, in context: ModelContext) -> [FoodEntry] {
        var last = FetchDescriptor<FoodEntry>(
            predicate: #Predicate { $0.meal == meal && $0.day < day },
            sortBy: [SortDescriptor(\.day, order: .reverse)])
        last.fetchLimit = 1
        guard let found = try? context.fetch(last).first?.day else { return [] }
        let entries = FetchDescriptor<FoodEntry>(
            predicate: #Predicate { $0.meal == meal && $0.day == found },
            sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(entries)) ?? []
    }

    static func copy(_ entries: [FoodEntry], to day: Int, in context: ModelContext, now: Date = .now) {
        for (index, entry) in entries.enumerated() {
            // Des dates distinctes : elles ordonnent le repas et évitent les doublons à la restauration.
            context.insert(FoodEntry(day: day, meal: entry.meal,
                                     createdAt: now.addingTimeInterval(Double(index) / 1000),
                                     name: entry.name, unit: entry.unit, quantity: entry.quantity,
                                     protein: entry.protein, carbs: entry.carbs, fat: entry.fat, kcal: entry.kcal))
        }
        context.saveReporting()
    }

    /// Le profil vient de la sauvegarde, les aliments sont fusionnés par nom, le journal sans doublon.
    static func applyNutrition(_ backup: Backup, to context: ModelContext) throws {
        if let data = backup.profile {
            if let old = try nutritionProfile(context) { context.delete(old) }
            context.insert(NutritionProfile(
                weightKg: data.weightKg, bodyFat: data.bodyFat, activity: data.activity, surplus: data.surplus,
                deficit: data.deficit, proteinPerKg: data.proteinPerKg, fatPerKg: data.fatPerKg,
                goal: data.goal, followsWeighIns: data.followsWeighIns))
        }
        var foods = Dictionary(try context.fetch(FetchDescriptor<Food>()).map { ($0.name, $0) },
                               uniquingKeysWith: { first, _ in first })
        for data in backup.foods ?? [] {
            if let food = foods[data.name] {
                food.unit = data.unit
                food.protein = data.protein
                food.carbs = data.carbs
                food.fat = data.fat
                food.kcal = data.kcal
            } else {
                let food = Food(name: data.name, unit: data.unit, protein: data.protein, carbs: data.carbs,
                                fat: data.fat, kcal: data.kcal)
                context.insert(food)
                foods[data.name] = food
            }
        }
        var known = Set(try context.fetch(FetchDescriptor<FoodEntry>()).map(\.createdAt))
        for data in backup.meals ?? [] where known.insert(data.createdAt).inserted {
            context.insert(FoodEntry(day: data.day, meal: data.meal, createdAt: data.createdAt, name: data.name,
                                     unit: data.unit, quantity: data.quantity, protein: data.protein,
                                     carbs: data.carbs, fat: data.fat, kcal: data.kcal))
        }
    }
}

extension Backup {
    func validateNutrition() throws {
        func valid(_ values: [Double]) -> Bool { values.allSatisfy { (0...100_000).contains($0) } }
        if let profile {
            guard valid([profile.weightKg, profile.activity, profile.proteinPerKg, profile.fatPerKg]),
                  (0..<1).contains(profile.bodyFat), (0...1).contains(profile.surplus),
                  (0...1).contains(profile.deficit)
            else { throw Failure.invalid("profil hors limites") }
        }
        guard (foods ?? []).allSatisfy({ valid([$0.protein, $0.carbs, $0.fat, $0.kcal]) }),
              (meals ?? []).allSatisfy({ valid([$0.quantity, $0.protein, $0.carbs, $0.fat, $0.kcal]) })
        else { throw Failure.invalid("aliment hors limites") }
    }
}

extension Backup.ProfileData {
    @MainActor init(_ profile: NutritionProfile) {
        self.init(weightKg: profile.weightKg, bodyFat: profile.bodyFat, activity: profile.activity,
                  surplus: profile.surplus, deficit: profile.deficit, proteinPerKg: profile.proteinPerKg,
                  fatPerKg: profile.fatPerKg, goal: profile.goal, followsWeighIns: profile.followsWeighIns)
    }
}

extension Backup.FoodData {
    @MainActor init(_ food: Food) {
        self.init(name: food.name, unit: food.unit, protein: food.protein, carbs: food.carbs, fat: food.fat,
                  kcal: food.kcal)
    }
}

extension Backup.MealData {
    @MainActor init(_ entry: FoodEntry) {
        self.init(day: entry.day, meal: entry.meal, createdAt: entry.createdAt, name: entry.name,
                  unit: entry.unit, quantity: entry.quantity, protein: entry.protein, carbs: entry.carbs,
                  fat: entry.fat, kcal: entry.kcal)
    }
}
