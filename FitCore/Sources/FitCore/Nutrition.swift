import Foundation

/// Unité d'un aliment. Les valeurs sont données pour 100 g, 100 ml ou une pièce.
public enum FoodUnit: String, CaseIterable, Sendable, Codable {
    case gram = "g", milliliter = "ml", piece = "u"

    public var reference: Double { self == .piece ? 1 : 100 }
    public var basis: String { self == .piece ? "1 pièce" : "100 \(rawValue)" }
}

public struct Macros: Equatable, Sendable {
    public var protein, carbs, fat, kcal: Double

    public init(protein: Double = 0, carbs: Double = 0, fat: Double = 0, kcal: Double = 0) {
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.kcal = kcal
    }

    /// Les valeurs d'une quantité, à partir de celles de la référence de l'unité.
    public func scaled(quantity: Double, unit: FoodUnit) -> Macros {
        let factor = quantity / unit.reference
        return Macros(protein: protein * factor, carbs: carbs * factor, fat: fat * factor, kcal: kcal * factor)
    }

    public static func + (a: Macros, b: Macros) -> Macros {
        Macros(protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat, kcal: a.kcal + b.kcal)
    }
}

public enum NutritionGoal: String, CaseIterable, Sendable {
    case cut, bulk
    public var label: String { self == .cut ? "Sèche" : "Prise de masse" }
}

public enum ActivityLevel {
    /// Les multiplicateurs du calculateur.
    public static let all: [(value: Double, label: String)] = [
        (1.15, "Peu ou pas de sport"),
        (1.25, "Sport 1 à 2 fois par semaine"),
        (1.4, "Sport 3 à 5 fois par semaine"),
        (1.55, "Sport 6 à 7 fois par semaine"),
        (1.7, "Sport 6 à 7 fois et travail physique"),
    ]
}

/// Ce qu'il faut connaître de la personne. Les valeurs par défaut sont celles du calculateur.
public struct BodyProfile: Equatable, Sendable {
    public var weightKg: Double
    /// 0,2 pour 20 %.
    public var bodyFat: Double
    public var activity: Double
    public var surplus: Double
    public var deficit: Double
    /// Grammes par kilo de masse sèche.
    public var proteinPerKg: Double
    public var fatPerKg: Double

    public init(weightKg: Double, bodyFat: Double, activity: Double = 1.55, surplus: Double = 0.05,
                deficit: Double = 0.10, proteinPerKg: Double = 1.7, fatPerKg: Double = 0.8) {
        self.weightKg = weightKg
        self.bodyFat = bodyFat
        self.activity = activity
        self.surplus = surplus
        self.deficit = deficit
        self.proteinPerKg = proteinPerKg
        self.fatPerKg = fatPerKg
    }

    public var leanMass: Double { (1 - bodyFat) * weightKg }
    /// Formule de Katch-McArdle, puis multiplicateur d'activité.
    public var maintenance: Double { (370 + 21.6 * leanMass) * activity }

    public func plan(_ goal: NutritionGoal) -> NutritionPlan {
        let exact = maintenance * (goal == .cut ? 1 - deficit : 1 + surplus)
        let calories = round(exact, to: 50)
        let protein = proteinPerKg * leanMass
        let fat = fatPerKg * leanMass
        // Les glucides prennent les calories restantes, jamais moins que zéro.
        let carbs = max(0, (calories - protein * 4 - fat * 9) / 4)
        return NutritionPlan(
            calories: calories,
            exact: Macros(protein: protein, carbs: carbs, fat: fat, kcal: calories),
            target: Macros(protein: round(protein, to: 5), carbs: round(carbs, to: 5), fat: round(fat, to: 5),
                           kcal: calories))
    }

    /// Le MROUND du tableur.
    private func round(_ value: Double, to step: Double) -> Double { (value / step).rounded() * step }
}

public struct NutritionPlan: Equatable, Sendable {
    public let calories: Double
    /// Grammes avant arrondi.
    public let exact: Macros
    /// Grammes arrondis au multiple de 5, l'objectif à suivre.
    public let target: Macros

    /// Part de chaque macro dans les calories.
    public var shares: (protein: Double, carbs: Double, fat: Double) {
        guard calories > 0 else { return (0, 0, 0) }
        return (exact.protein * 4 / calories, exact.carbs * 4 / calories, exact.fat * 9 / calories)
    }

    /// Les protéines et les graisses dépassent à elles seules les calories visées.
    public var overflows: Bool { exact.protein * 4 + exact.fat * 9 > calories }
}
