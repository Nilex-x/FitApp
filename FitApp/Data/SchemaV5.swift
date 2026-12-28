import Foundation
import SwiftData

// Schéma figé pour la migration.
enum SchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)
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
        /// Stratégie de progression choisie. Nil : double progression.
        var progression: String?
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
        /// La recommandation de charge a été écartée pour cette séance.
        var adviceDismissed: Bool = false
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
        /// Une série d'échauffement ne compte ni pour la progression, ni pour le volume, ni pour les records.
        var isWarmup: Bool = false
        /// Répétitions en réserve, saisie détaillée facultative.
        var rir: Int?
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
