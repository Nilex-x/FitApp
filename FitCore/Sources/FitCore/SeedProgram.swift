/// Programme PPL préchargé au premier lancement.
public struct SeedExercise: Sendable {
    public let key: String
    public let name: String
    public let muscles: [String]
    public let equipment: String
    public let increment: Double
    public let sets: Int
    public let repMin: Int
    public let repMax: Int
    public let rest: Int
    public let supersetGroup: Int?
}

public struct SeedWorkout: Sendable {
    public let name: String
    /// Numérotation de `Calendar` : 1 = dimanche, 2 = lundi.
    public let weekdays: [Int]
    public let exercises: [SeedExercise]
}

public enum SeedProgram {
    /// 6 pour 10 reps sur les polyarticulaires, sinon 3 reps sous le haut.
    public static func defaultRepMin(repMax: Int, isCompound: Bool) -> Int {
        isCompound && repMax == 10 ? 6 : max(1, repMax - 3)
    }

    private static func ex(
        _ key: String, _ name: String, _ muscles: [String], _ equipment: String,
        _ sets: Int, _ repMax: Int, _ rest: Int,
        compound: Bool = false, superset: Int? = nil
    ) -> SeedExercise {
        SeedExercise(
            key: key, name: name, muscles: muscles, equipment: equipment,
            increment: compound && equipment != "Haltères" ? 2.5 : 1,
            sets: sets, repMin: defaultRepMin(repMax: repMax, isCompound: compound), repMax: repMax,
            rest: rest, supersetGroup: superset
        )
    }

    public static let workouts: [SeedWorkout] = [
        SeedWorkout(name: "Push", weekdays: [2, 5], exercises: [
            ex("developpe-couche-barre", "Développé couché barre", ["Pectoraux", "Triceps"], "Barre", 3, 10, 120, compound: true),
            ex("developpe-incline-halteres", "Développé incliné haltères", ["Pectoraux", "Épaules"], "Haltères", 3, 10, 120, compound: true),
            ex("pec-fly-machine", "Pec fly machine", ["Pectoraux"], "Machine", 3, 12, 90),
            ex("extension-triceps-overhead", "Extension triceps overhead", ["Triceps"], "Poulie", 3, 12, 90),
            ex("pushdown-corde", "Pushdown corde", ["Triceps"], "Poulie", 3, 15, 90),
            ex("elevations-laterales-assis", "Élévations latérales assis", ["Épaules"], "Haltères", 5, 15, 90),
        ]),
        SeedWorkout(name: "Pull", weekdays: [3, 6], exercises: [
            ex("tirage-vertical-barre", "Tirage vertical prise barre", ["Dos", "Biceps"], "Poulie", 3, 10, 90, compound: true),
            ex("tirage-horizontal-serre", "Tirage horizontal prise serrée", ["Dos", "Biceps"], "Poulie", 3, 10, 90, compound: true),
            ex("tirage-vertical-unilateral", "Tirage vertical unilatéral prise neutre", ["Dos", "Biceps"], "Poulie", 3, 15, 90, compound: true),
            ex("tirage-horizontal-large", "Tirage horizontal prise large", ["Dos", "Épaules"], "Poulie", 3, 10, 90, compound: true),
            ex("curl-incline", "Curl incliné", ["Biceps"], "Haltères", 3, 10, 90, superset: 1),
            ex("curl-marteau", "Curl marteau", ["Biceps", "Avant-bras"], "Haltères", 3, 10, 90, superset: 1),
            ex("curl-pupitre-machine", "Curl pupitre machine", ["Biceps"], "Machine", 2, 15, 90),
            ex("oiseau", "Oiseau (ou face pull)", ["Épaules"], "Haltères", 3, 15, 90),
            ex("rotation-externe-elastique", "Rotation externe à l'élastique", ["Épaules"], "Élastique", 3, 15, 90),
        ]),
        SeedWorkout(name: "Legs", weekdays: [4, 7], exercises: [
            ex("squat-barre", "Squat barre", ["Quadriceps", "Fessiers"], "Barre", 3, 10, 120, compound: true),
            ex("souleve-de-terre-roumain", "Soulevé de terre roumain", ["Ischio-jambiers", "Fessiers"], "Barre", 3, 12, 90, compound: true),
            ex("hack-squat", "Hack squat", ["Quadriceps", "Fessiers"], "Machine", 3, 10, 120, compound: true),
            ex("leg-curl", "Leg curl", ["Ischio-jambiers"], "Machine", 3, 12, 90, superset: 1),
            ex("leg-extension", "Leg extension", ["Quadriceps"], "Machine", 3, 12, 90, superset: 1),
            ex("extension-mollets", "Extension mollets", ["Mollets"], "Machine", 3, 20, 45),
        ]),
    ]
}
