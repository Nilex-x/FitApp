import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct MigrationTests {
    @Test func uneBaseV1SurDisqueGardeSesDonnees() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v1.store")

        // Une séance terminée, une en cours et une pesée, écrites avec l'ancien schéma.
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV1.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            let exercise = SchemaV1.Exercise(key: "squat", name: "Squat", muscles: ["Quadriceps"],
                                             equipment: "Barre", increment: 2.5)
            context.insert(exercise)
            for (start, finished) in [(1000.0, true), (2000.0, false)] {
                let session = SchemaV1.WorkoutSession(startedAt: Date(timeIntervalSince1970: start),
                                                      name: "Legs", isDeload: false)
                context.insert(session)
                if finished { session.endedAt = Date(timeIntervalSince1970: start + 60) }
                let entry = SchemaV1.SessionExercise(position: 0, supersetGroup: nil, repMin: 6, repMax: 10,
                                                     restSeconds: 120)
                context.insert(entry)
                entry.exercise = exercise
                entry.session = session
                let set = SchemaV1.SetEntry(position: 0, weight: 100, reps: 8)
                context.insert(set)
                set.sessionExercise = entry
                set.completedAt = session.startedAt
            }
            context.insert(SchemaV1.BodyWeight(date: Date(timeIntervalSince1970: 0), kg: 70, source: "health"))
            try context.save()
        }

        let context = ModelContext(try Store.makeContainer(url: url))
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt)]))
        #expect(sessions.map { $0.endedAt != nil } == [true, false])
        #expect(sessions.map { $0.ordered.first?.done.first?.weight } == [100, 100])
        #expect(sessions[0].ordered[0].plannedSets == nil)
        #expect(sessions[0].ordered[0].exercise?.name == "Squat")
        let weight = try #require(try context.fetch(FetchDescriptor<BodyWeight>()).first)
        #expect(weight.kg == 70 && weight.healthUUID == nil)
    }
}

extension MigrationTests {
    @Test func uneSerieV2ResteSansRessentiInvente() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v2.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV2.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            let entry = SchemaV2.SessionExercise(position: 0, supersetGroup: nil, repMin: 6,
                                                repMax: 10, restSeconds: 90)
            entry.plannedSets = 3
            context.insert(entry)
            let set = SchemaV2.SetEntry(position: 0, weight: 55, reps: 7)
            context.insert(set)
            set.completedAt = .now
            set.sessionExercise = entry
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        let set = try #require(try context.fetch(FetchDescriptor<SetEntry>()).first)
        #expect(set.sessionExercise?.plannedSets == 3)
        #expect(set.reps == 7 && set.weight == 55 && set.completedAt != nil)
        #expect(set.difficulty == nil && set.muscleFailure == nil)
    }
}

extension MigrationTests {
    @Test func uneBaseV3GardeSesDonneesSansReglagesInventes() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v3.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV3.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            let exercise = SchemaV3.Exercise(key: "squat", name: "Squat", muscles: [], equipment: "Barre",
                                             increment: 2.5)
            context.insert(exercise)
            let session = SchemaV3.WorkoutSession(startedAt: .now, name: "Legs", isDeload: false)
            context.insert(session)
            let entry = SchemaV3.SessionExercise(position: 0, supersetGroup: nil, repMin: 6, repMax: 10,
                                                 restSeconds: 90)
            context.insert(entry)
            entry.exercise = exercise
            entry.session = session
            let set = SchemaV3.SetEntry(position: 0, weight: 80, reps: 6)
            context.insert(set)
            set.difficulty = "Difficile"
            set.completedAt = .now
            set.sessionExercise = entry
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        let set = try #require(try context.fetch(FetchDescriptor<SetEntry>()).first)
        #expect(set.weight == 80 && set.difficulty == "Difficile")
        #expect(set.sessionExercise?.exercise?.name == "Squat")
        #expect(set.sessionExercise?.exercise?.seat == nil && set.sessionExercise?.session?.note == nil)
    }
}

extension MigrationTests {
    @Test func uneBaseV4DevientV5SansEchauffementInvente() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v4.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV4.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            let entry = SchemaV4.SessionExercise(position: 0, supersetGroup: nil, repMin: 6, repMax: 10,
                                                 restSeconds: 90)
            context.insert(entry)
            let set = SchemaV4.SetEntry(position: 0, weight: 40, reps: 12)
            context.insert(set)
            set.completedAt = .now
            set.sessionExercise = entry
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        let set = try #require(try context.fetch(FetchDescriptor<SetEntry>()).first)
        #expect(set.weight == 40 && !set.isWarmup && set.rir == nil)
        #expect(set.sessionExercise?.adviceDismissed == false)
    }
}

extension MigrationTests {
    @Test func uneBaseV5DevientV6() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v5.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV5.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            context.insert(SchemaV5.WorkoutSession(startedAt: .now, name: "Legs", isDeload: false))
            context.insert(SchemaV5.WorkoutTemplate(name: "Legs", weekdays: [2], position: 0))
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        #expect(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.templateID == nil)
        #expect(try context.fetch(FetchDescriptor<WorkoutTemplate>()).first?.uid == nil)
        #expect(try context.fetchCount(FetchDescriptor<MuscleGoal>()) == 0)
    }
}

extension MigrationTests {
    @Test func uneBaseV6RejointUnProgramme() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v6.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV6.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            context.insert(SchemaV6.WorkoutTemplate(name: "Legs", weekdays: [2], position: 0))
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        try Store.ensureProgram(context)
        let template = try #require(try context.fetch(FetchDescriptor<WorkoutTemplate>()).first)
        #expect(template.program?.isActive == true && template.weekdays == [2])
    }
}

extension MigrationTests {
    @Test func uneBaseV7DevientV8SansPreferenceInventee() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "v7.store")
        try autoreleasepool {
            let container = try ModelContainer(for: Schema(versionedSchema: SchemaV7.self),
                                               configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            context.insert(SchemaV7.Exercise(key: "squat", name: "Squat", muscles: [], equipment: "Barre", increment: 2.5))
            try context.save()
        }
        let context = ModelContext(try Store.makeContainer(url: url))
        let exercise = try #require(try context.fetch(FetchDescriptor<Exercise>()).first)
        #expect(exercise.name == "Squat" && exercise.preference == nil)
    }
}
