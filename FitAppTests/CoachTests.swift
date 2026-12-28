import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct CoachTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func pushSession() throws -> WorkoutSession {
        let push = try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))[0]
        return Store.startSession(from: push, deload: false, in: context)
    }

    private func facePull() throws -> Exercise {
        try Store.exercise(for: try #require(Catalog.byID["Face_Pull"]), in: context)
    }

    @Test func chaqueMuscleDuProgrammeADesRemplacants() {
        for seed in SeedProgram.workouts.flatMap(\.exercises) {
            let found = Coach.candidates(muscle: seed.muscles[0], excluding: Catalog.french[seed.key]?.catalog, equipment: "Tous")
            #expect(!found.isEmpty, "\(seed.muscles[0])")
            #expect(found.count <= 12)
            #expect(found.allSatisfy { $0.muscles.first == seed.muscles[0] && $0.id != Catalog.french[seed.key]?.catalog })
        }
    }

    @Test func remplacementAvantToutesSeries() throws {
        let session = try pushSession()
        let entry = session.ordered[0]
        let other = try facePull()
        Store.replace(entry, with: other, in: context)
        #expect(session.ordered.count == 6)
        #expect(entry.exercise === other)
        #expect(entry.sets.count == 3)
    }

    @Test func remplacementApresUneSerieGardeLaSerieFaite() throws {
        let session = try pushSession()
        let entry = session.ordered[0]
        entry.ordered[0].completedAt = .now
        let original = entry.exercise
        let other = try facePull()
        Store.replace(entry, with: other, in: context)
        let ordered = session.ordered
        #expect(ordered.count == 7)
        #expect(ordered.map(\.position) == Array(0...6))
        #expect(ordered[0].exercise === original && ordered[0].sets.count == 1)
        #expect(ordered[1].exercise === other && ordered[1].ordered.map(\.position) == [1, 2])
    }
}
