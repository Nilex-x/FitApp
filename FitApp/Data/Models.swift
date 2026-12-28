import FitCore
import Foundation
import SwiftData

// Tout changement de modèle ajoute un schéma et une étape de migration,
// pour qu'une réinstallation conserve les données.
enum SchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Exercise.self, WorkoutTemplate.self, TemplateExercise.self,
         WorkoutSession.self, SessionExercise.self, SetEntry.self, BodyWeight.self]
    }

    @Model final class Exercise {
        @Attribute(.unique) var key: String
        var name: String
        var muscles: [String]
        var equipment: String
        var increment: Double
        /// Note personnelle et réglages de la machine, retrouvés à chaque séance.
        var note: String?
        var seat: String?
        var backrest: String?
        var handle: String?
        var pulley: String?
        var machineID: String?
        @Relationship(inverse: \TemplateExercise.exercise) var templateUses: [TemplateExercise] = []
        @Relationship(inverse: \SessionExercise.exercise) var sessionUses: [SessionExercise] = []

        init(key: String, name: String, muscles: [String], equipment: String, increment: Double) {
            self.key = key
            self.name = name
            self.muscles = muscles
            self.equipment = equipment
            self.increment = increment
        }
    }

    @Model final class WorkoutTemplate {
        var name: String
        var weekdays: [Int]
        var position: Int
        @Relationship(deleteRule: .cascade, inverse: \TemplateExercise.template)
        var exercises: [TemplateExercise] = []

        init(name: String, weekdays: [Int], position: Int) {
            self.name = name
            self.weekdays = weekdays
            self.position = position
        }
    }

    @Model final class TemplateExercise {
        var position: Int
        var sets: Int
        var repMin: Int
        var repMax: Int
        var restSeconds: Int
        var supersetGroup: Int?
        var exercise: Exercise?
        var template: WorkoutTemplate?

        init(position: Int, sets: Int, repMin: Int, repMax: Int, restSeconds: Int, supersetGroup: Int? = nil) {
            self.position = position
            self.sets = sets
            self.repMin = repMin
            self.repMax = repMax
            self.restSeconds = restSeconds
            self.supersetGroup = supersetGroup
        }
    }

    @Model final class WorkoutSession {
        var startedAt: Date
        var endedAt: Date?
        var name: String
        var feeling: String?
        var isDeload: Bool
        var note: String?
        @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
        var exercises: [SessionExercise] = []

        init(startedAt: Date, name: String, isDeload: Bool) {
            self.startedAt = startedAt
            self.name = name
            self.isDeload = isDeload
        }
    }

    @Model final class SessionExercise {
        var position: Int
        var supersetGroup: Int?
        var repMin: Int
        var repMax: Int
        var restSeconds: Int
        /// Séries prévues ce jour-là. Nil pour les séances d'avant la V2.
        var plannedSets: Int?
        var exercise: Exercise?
        var session: WorkoutSession?
        @Relationship(deleteRule: .cascade, inverse: \SetEntry.sessionExercise)
        var sets: [SetEntry] = []

        init(position: Int, supersetGroup: Int?, repMin: Int, repMax: Int, restSeconds: Int) {
            self.position = position
            self.supersetGroup = supersetGroup
            self.repMin = repMin
            self.repMax = repMax
            self.restSeconds = restSeconds
        }
    }

    @Model final class SetEntry {
        var position: Int
        var weight: Double?
        var reps: Int
        var completedAt: Date?
        var difficulty: String?
        var muscleFailure: Bool?
        var sessionExercise: SessionExercise?

        init(position: Int, weight: Double?, reps: Int) {
            self.position = position
            self.weight = weight
            self.reps = reps
        }
    }

    @Model final class BodyWeight {
        var date: Date
        var kg: Double
        var source: String
        /// Identifiant de l'échantillon Apple Santé, pour suivre ses suppressions.
        var healthUUID: UUID?

        init(date: Date, kg: Double, source: String) {
            self.date = date
            self.kg = kg
            self.source = source
        }
    }
}

typealias Exercise = SchemaV4.Exercise
typealias WorkoutTemplate = SchemaV4.WorkoutTemplate
typealias TemplateExercise = SchemaV4.TemplateExercise
typealias WorkoutSession = SchemaV4.WorkoutSession
typealias SessionExercise = SchemaV4.SessionExercise
typealias SetEntry = SchemaV4.SetEntry
typealias BodyWeight = SchemaV4.BodyWeight

enum MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self] }
    static var stages: [MigrationStage] {
        // Seulement des champs facultatifs ajoutés : la migration automatique suffit.
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
        ]
    }
}

extension WorkoutTemplate {
    var ordered: [TemplateExercise] { exercises.sorted { $0.position < $1.position } }
}

extension WorkoutSession {
    var ordered: [SessionExercise] { exercises.sorted { $0.position < $1.position } }
}

extension SessionExercise {
    var ordered: [SetEntry] { sets.sorted { $0.position < $1.position } }
    var done: [PerformedSet] {
        ordered.filter { $0.completedAt != nil }.map { PerformedSet(weight: $0.weight, reps: $0.reps, muscleFailure: $0.muscleFailure == true) }
    }
}
