import Testing
@testable import FitCore

/// Les attendus sont les valeurs calculées par le fichier Numbers.
@Suite struct NutritionTests {
    let profile = BodyProfile(weightKg: 88, bodyFat: 0.2)

    @Test func maintenanceEtSecheCommeLeTableur() {
        #expect(abs(profile.maintenance - 2930.492) < 0.001)
        let cut = profile.plan(.cut)
        #expect(cut.calories == 2650)
        #expect(abs(cut.exact.protein - 119.68) < 0.001 && abs(cut.exact.carbs - 416.1) < 0.001)
        #expect(cut.target == Macros(protein: 120, carbs: 415, fat: 55, kcal: 2650))
        #expect(abs(cut.shares.carbs - 0.628075) < 0.00001)
        #expect(!cut.overflows)
    }

    @Test func priseDeMasseCommeLeTableur() {
        let bulk = profile.plan(.bulk)
        #expect(bulk.target == Macros(protein: 120, carbs: 530, fat: 55, kcal: 3100))
    }

    @Test func lesGlucidesNeDeviennentPasNegatifs() {
        var profile = profile
        profile.fatPerKg = 5
        let plan = profile.plan(.cut)
        #expect(plan.exact.carbs == 0 && plan.overflows)
    }

    @Test func quantitesEnGrammesEtEnPieces() {
        let rice = Macros(protein: 6.7, carbs: 80, fat: 1, kcal: 354).scaled(quantity: 150, unit: .gram)
        #expect(abs(rice.kcal - 531) < 0.001 && abs(rice.carbs - 120) < 0.001)
        let eggs = Macros(protein: 4.1, carbs: 0.3, fat: 0, kcal: 18).scaled(quantity: 4, unit: .piece)
        #expect(abs(eggs.kcal - 72) < 0.001 && abs(eggs.protein - 16.4) < 0.001)
    }

    @Test func alimentsSansDoublon() {
        #expect(Set(SeedFood.all.map(\.name)).count == SeedFood.all.count)
        #expect(SeedFood.all.count > 50)
    }
}
