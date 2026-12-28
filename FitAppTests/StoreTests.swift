import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct StoreTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func templates() throws -> [WorkoutTemplate] {
        try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))
    }

    @Test func programmePrechargeUneSeuleFois() throws {
        try Store.seedIfNeeded(context)
        #expect(try templates().map(\.name) == ["Push", "Pull", "Legs"])
        #expect(try templates().map { $0.ordered.count } == [6, 9, 6])
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 21)
    }

    @Test func seanceSuivantePreremplie() throws {
        let push = try templates()[0]
        let first = Store.startSession(from: push, deload: false, in: context, now: Date(timeIntervalSince1970: 0))
        for set in first.ordered[0].sets {
            set.weight = 60
            set.reps = 10
            set.completedAt = .now
        }
        #expect(Store.finish(first, in: context))
        #expect(first.ordered[1].sets.isEmpty)

        let next = Store.startSession(from: push, deload: false, in: context)
        let bench = next.ordered[0]
        #expect(bench.ordered.map(\.weight) == [60, 60, 60])
        #expect(bench.ordered.map(\.reps) == [10, 10, 10])
        #expect(Store.advice(for: bench, performed: Store.lastPerformance(of: bench.exercise!), plannedSets: 3)
                == .increase(weight: 62.5, reps: 6))
    }

    @Test func dechargeMoitieDesSeriesEtHorsHistorique() throws {
        let push = try templates()[0]
        let session = Store.startSession(from: push, deload: true, in: context)
        #expect(session.ordered.map { $0.sets.count } == [2, 2, 2, 2, 2, 3])
        let set = session.ordered[0].ordered[0]
        set.weight = 40
        set.completedAt = .now
        Store.finish(session, in: context)
        #expect(Store.lastPerformance(of: session.ordered[0].exercise!).isEmpty)
    }

    @Test func seanceVideNonEnregistree() throws {
        let session = Store.startSession(from: try templates()[0], deload: false, in: context)
        #expect(!Store.finish(session, in: context))
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSession>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 0)
    }
}
