import Foundation
import SwiftData

// Schéma figé pour la migration.
enum SchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Exercise.self, WorkoutTemplate.self, TemplateExercise.self,
         WorkoutSession.self, SessionExercise.self, SetEntry.self, BodyWeight.self,
         MuscleGoal.self, PlannedDay.self, Program.self]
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
        /// « favorite » ou « avoid » pour les suggestions du coach.
        var preference: String?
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
        /// Identifiant stable, attribué à la première séance lancée.
        var uid: UUID?
        var program: Program?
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
        /// Type de série. Nil : normale.
        var kind: String?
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
        /// Programme d'origine. Nil pour les séances d'avant la V1.3.
        var templateID: UUID?
        /// Semaine du cycle (à partir de 1) le jour de la séance. Nil hors cycle.
        var cycleWeek: Int?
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
        /// Pourcentage de charge ajouté par le cycle ce jour-là.
        var cycleLoad: Double = 0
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
        /// Type de série. Nil : normale.
        var kind: String?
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

    /// Cible hebdomadaire réglée. Un maximum à zéro retire l'objectif.
    @Model final class MuscleGoal {
        @Attribute(.unique) var muscle: String
        var minimum: Double
        var maximum: Double

        init(muscle: String, minimum: Double, maximum: Double) {
            self.muscle = muscle
            self.minimum = minimum
            self.maximum = maximum
        }
    }

    /// Exception datée au planning, ou jour passé figé. `workout` nil : repos.
    @Model final class PlannedDay {
        /// 20261228.
        @Attribute(.unique) var day: Int
        var workout: String?

        init(day: Int, workout: String?) {
            self.day = day
            self.workout = workout
        }
    }

    /// Un ensemble de séances, avec son cycle éventuel. Un seul est actif.
    @Model final class Program {
        @Attribute(.unique) var uid: UUID
        var name: String
        var position: Int
        var isActive: Bool = false
        var isArchived: Bool = false
        /// Semaines du cycle, en JSON. Nil : pas de cycle.
        var cycleData: Data?
        var cycleStart: Date?
        @Relationship(deleteRule: .cascade, inverse: \WorkoutTemplate.program)
        var templates: [WorkoutTemplate] = []

        init(uid: UUID = UUID(), name: String, position: Int) {
            self.uid = uid
            self.name = name
            self.position = position
        }
    }
}
