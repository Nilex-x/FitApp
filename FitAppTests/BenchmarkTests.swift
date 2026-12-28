import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

/// Mesures sur un historique simulé de 1 500 séances (environ 5 ans), écrit sur disque.
/// Désactivé par défaut : TEST_RUNNER_FITAPP_BENCH=1 xcodebuild test …
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["FITAPP_BENCH"] != nil))
struct BenchmarkTests {
    @Test func cinqAns() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "bench.store")

        try autoreleasepool {
            let context = ModelContext(try Store.makeContainer(url: url))
            try Store.seedIfNeeded(context)
            let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))
            for index in 0..<1500 {
                let template = templates[index % 3]
                let start = Date.now.addingTimeInterval(Double(index - 1500) * 86_400)
                let session = WorkoutSession(startedAt: start, name: template.name, isDeload: false)
                context.insert(session)
                session.endedAt = start.addingTimeInterval(3600)
                for item in template.ordered {
                    let entry = SessionExercise(position: item.position, supersetGroup: nil,
                                                repMin: item.repMin, repMax: item.repMax, restSeconds: 90)
                    context.insert(entry)
                    entry.exercise = item.exercise
                    entry.session = session
                    for position in 0..<3 {
                        let set = SetEntry(position: position, weight: 60, reps: 8)
                        context.insert(set)
                        set.completedAt = start
                        set.sessionExercise = entry
                    }
                }
                if index % 100 == 99 { try context.save() }
            }
            try context.save()
        }

        // Chaque mesure repart d'un contexte neuf, comme à l'ouverture de l'app.
        func measure(_ label: String, _ work: (ModelContext) throws -> Void) throws {
            var times: [Duration] = []
            for _ in 0..<3 {
                try autoreleasepool {
                    let context = ModelContext(try Store.makeContainer(url: url))
                    times.append(try ContinuousClock().measure { try work(context) })
                }
            }
            print("BENCH \(label): \(times.sorted()[1])")
        }

        try measure("ouvrir une séance Pull (9 dernières performances)") { context in
            let pull = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[1]
            for item in pull.ordered { _ = Store.lastPerformance(of: item.exercise!) }
        }
        try measure("records de tous les exercices") { context in
            _ = Store.histories(in: context).mapValues { Records(sessions: $0.map(\.sets)) }
        }
        try measure("volume de la semaine") { context in
            let week = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: .now)!
            let sessions = try context.fetch(FetchDescriptor(predicate: Store.sessions(in: week)))
            _ = Store.weeklyVolume(sessions, week: week)
        }
        try measure("V1.3 : volume sur 52 semaines") { context in _ = Store.weekVolumes(52, in: context) }
        try measure("V1.3 : volume sur « Tout »") { context in _ = Store.weekVolumes(520, in: context) }
        try measure("V1.3 : accueil (dernière séance et ses records)") { context in
            var last = FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            last.fetchLimit = 1
            _ = Store.newRecords(in: try context.fetch(last)[0])
        }
        try measure("V1.3 : toutes les séances terminées (accueil, calendrier)") { context in
            _ = Store.finishedSessions(since: .distantPast, in: context)
        }
        try measure("filtrer les 897 fiches par muscle et par nom") { _ in
            _ = Catalog.entries.filter { $0.muscles.contains("Dos") && $0.name.localizedStandardContains("row") }
        }
    }
}
