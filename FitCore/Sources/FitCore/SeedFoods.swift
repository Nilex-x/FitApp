// Liste de l'onglet « Aliments » du calculateur Numbers. Les valeurs manifestement
// fausses du tableur sont remplacées par des valeurs usuelles.
// Valeurs pour 100 g ou 100 ml, ou pour une pièce.
public struct SeedFood: Sendable {
    public let name: String
    public let unit: FoodUnit
    public let values: Macros

    init(_ name: String, _ unit: FoodUnit, _ protein: Double, _ carbs: Double, _ fat: Double, _ kcal: Double) {
        self.name = name
        self.unit = unit
        values = Macros(protein: protein, carbs: carbs, fat: fat, kcal: kcal)
    }

    public static let all: [SeedFood] = [
        .init("Avocat", .gram, 2, 3.5, 22, 220),
        .init("Baked beans", .gram, 8.4, 13, 0.8, 93),
        .init("Banane", .gram, 1.5, 20, 0, 86),
        .init("Beurre", .gram, 0.7, 0.5, 80, 725),
        .init("Bière", .milliliter, 0.4, 4, 0, 46),
        .init("Blanc d'œuf (53 g)", .piece, 4.1, 0.3, 0, 18),
        .init("Bœuf", .gram, 22, 0, 7, 151),
        .init("Brocolis", .gram, 3, 3, 0.3, 27),
        .init("Champignons", .milliliter, 1.6, 3.2, 0, 16),
        .init("Chocolat noir", .gram, 13.3, 36, 46.6, 566),
        .init("Chou-fleur", .gram, 1.3, 6.5, 0.1, 32),
        .init("Cottage cheese", .gram, 12, 4, 4, 100),
        .init("Croissant", .piece, 6, 27, 16, 280),
        .init("Energy Diet", .gram, 17, 19, 6.6, 210),
        .init("Épinards hachés", .gram, 2.9, 1.4, 0.4, 23),
        .init("Farine", .gram, 10, 75, 1.5, 354),
        .init("Fromage Blanc", .gram, 6.9, 4.3, 3, 72),
        .init("Flocon avoine complets", .gram, 13, 61, 7, 373),
        .init("Huile olive", .gram, 0, 0, 100, 900),
        .init("Saumon", .gram, 20.5, 0, 12.4, 194),
        .init("Haricot vert", .gram, 1.5, 2.6, 0.5, 23),
        .init("Jaune d'œuf (53 g)", .piece, 2.7, 0.1, 5.6, 61),
        .init("Lait", .gram, 3.2, 4.9, 1.5, 46),
        .init("Lentille", .gram, 6.1, 12, 0.4, 82),
        .init("Maïs doux", .gram, 2.4, 13, 1.2, 77),
        .init("Noix de cajou", .gram, 18, 30, 44, 553),
        .init("Oatmeal", .gram, 1.4, 9, 0.2, 43),
        .init("Oignons", .piece, 2, 8.8, 2, 63),
        .init("Pain de mie complet", .gram, 3, 17, 1.7, 99),
        .init("Pain de mie", .gram, 1.6, 21, 0.1, 91.3),
        .init("Patate douce", .gram, 1.6, 20, 0.1, 86),
        .init("Pâtes crues complètes", .gram, 13, 70, 2, 360),
        .init("Pâtes crues", .gram, 12, 71, 1.1, 348),
        .init("Peanut butter", .gram, 29, 12, 51, 628),
        .init("Petits pois", .gram, 5.4, 13, 0.4, 88),
        .init("Pois cassés", .gram, 22, 50, 2, 340),
        .init("Pomme", .gram, 2, 18, 0.1, 80.9),
        .init("Pomme dt", .gram, 23, 0, 1.5, 106),
        .init("Poulet", .gram, 23, 0, 1.5, 110),
        .init("Quinoa", .gram, 14, 63, 5.1, 366),
        .init("Raisins", .gram, 0.7, 16, 0.2, 70),
        .init("Ratatouille", .gram, 1, 6, 3, 55),
        .init("Riz cru", .gram, 6.7, 80, 1, 354),
        .init("Sardine", .gram, 21, 0.4, 16, 232),
        .init("Serré maigre", .gram, 10, 4, 0.2, 60),
        .init("Sirop d'agave", .gram, 0, 76, 0, 304),
        .init("Sucre", .gram, 0, 100, 0, 400),
        .init("Thon à l'eau", .gram, 25, 0, 1, 109),
        .init("Tofu", .gram, 12, 2, 7, 120),
        .init("Tomate pelée", .gram, 1.2, 3.5, 0.2, 21),
        .init("Tortillas (40g/pce)", .gram, 8, 50, 8, 310),
        .init("Viande séchée", .gram, 38, 1, 4, 195),
        .init("Whey Iso", .gram, 83.75, 5.2, 1.45, 369),
        .init("Whey prot", .gram, 71, 14, 5.8, 396),
        .init("Graine de lin", .gram, 19, 13, 31, 477),
    ]
}
