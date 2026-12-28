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
        #expect(try Store.finish(first, in: context))
        #expect(first.ordered[1].sets.isEmpty)

        let next = Store.startSession(from: push, deload: false, in: context)
        let bench = next.ordered[0]
        #expect(bench.ordered.map(\.weight) == [60, 60, 60])
        #expect(bench.ordered.map(\.reps) == [10, 10, 10])
        #expect(Store.advice(for: bench, performed: Store.lastPerformance(of: bench.exercise!))
                == .increase(weight: 62.5, reps: 6))
    }

    @Test func dechargeMoitieDesSeriesEtHorsHistorique() throws {
        let push = try templates()[0]
        let session = Store.startSession(from: push, deload: true, in: context)
        #expect(session.ordered.map { $0.sets.count } == [2, 2, 2, 2, 2, 3])
        let set = session.ordered[0].ordered[0]
        set.weight = 40
        set.completedAt = .now
        try Store.finish(session, in: context)
        #expect(Store.lastPerformance(of: session.ordered[0].exercise!).sets.isEmpty)
    }

    @Test func seanceVideNonEnregistree() throws {
        let session = Store.startSession(from: try templates()[0], deload: false, in: context)
        #expect(try !Store.finish(session, in: context))
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSession>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 0)
    }

    @Test func serieOublieeNeFaitPasMonterMemeSiLeProgrammeBaisse() throws {
        let push = try templates()[0]
        let first = Store.startSession(from: push, deload: false, in: context, now: Date(timeIntervalSince1970: 0))
        for set in first.ordered[0].ordered.prefix(2) {
            set.weight = 60
            set.reps = 10
            set.completedAt = .now
        }
        try Store.finish(first, in: context)

        push.ordered[0].sets = 2
        let next = Store.startSession(from: push, deload: false, in: context)
        let bench = next.ordered[0]
        #expect(Store.advice(for: bench, performed: Store.lastPerformance(of: bench.exercise!)) == .keep(weight: 60))
    }

    @Test func echecDEnregistrementPuisNouvelEssai() throws {
        struct DiskFull: Error {}
        let session = Store.startSession(from: try templates()[0], deload: false, in: context)
        session.ordered[0].ordered[0].completedAt = .now
        #expect(throws: DiskFull.self) { try Store.finish(session, in: context) { _ in throw DiskFull() } }
        // Rien ne doit rester en attente : un autre enregistrement ne clôt pas la séance.
        try context.save()
        #expect(session.endedAt == nil)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 20)
        #expect(session.ordered.reduce(0) { $0 + $1.sets.count } == 20)
        #expect(session.ordered[0].done.count == 1)
        #expect(try Store.finish(session, in: context))
        #expect(session.ordered.reduce(0) { $0 + $1.sets.count } == 1)
    }

    @Test func dernierePerformanceEstLaPlusRecente() throws {
        let push = try templates()[0]
        // Enregistrées dans le désordre : seule la date compte.
        for (day, weight) in [(2.0, 70.0), (3.0, 80.0), (1.0, 60.0)] {
            let session = Store.startSession(from: push, deload: false, in: context,
                                             now: Date(timeIntervalSince1970: day * 86_400))
            session.ordered[0].ordered[0].weight = weight
            session.ordered[0].ordered[0].completedAt = .now
            try Store.finish(session, in: context)
        }
        let bench = try #require(push.ordered[0].exercise)
        #expect(Store.lastPerformance(of: bench).sets.map(\.weight) == [80])
        #expect(Store.history(of: bench).map { $0.sets[0].weight } == [60, 70, 80])
        #expect(Store.histories(in: context)[bench.key]?.count == 3)
    }

    @Test func objectifDuJourConserveSiLaFourchetteChange() throws {
        let push = try templates()[0]
        push.ordered[0].repMax = 12
        let first = Store.startSession(from: push, deload: false, in: context, now: Date(timeIntervalSince1970: 0))
        for set in first.ordered[0].sets {
            set.weight = 60
            set.reps = 10
            set.completedAt = .now
        }
        try Store.finish(first, in: context)

        push.ordered[0].repMax = 10
        let bench = Store.startSession(from: push, deload: false, in: context).ordered[0]
        #expect(Store.advice(for: bench, performed: Store.lastPerformance(of: bench.exercise!)) == .keep(weight: 60))
    }
}

extension StoreTests {
    @Test func ordreDesToursEtFinSansRepos() throws {
        let session = Store.startSession(from: try templates()[0], deload: false, in: context)
        let a = session.ordered[0], b = session.ordered[1]
        a.supersetGroup = 99
        b.supersetGroup = 99
        #expect(session.nextSet === a.ordered[0])
        a.ordered[0].completedAt = .now
        #expect(session.nextSet === b.ordered[0])
        #expect(!session.needsRest(after: a.ordered[0]))
        b.ordered[0].completedAt = .now
        #expect(session.needsRest(after: b.ordered[0]))
        #expect(session.nextSet === a.ordered[1])
        for set in session.rounds.joined() { set.completedAt = .now }
        #expect(session.nextSet == nil)
        let final = try #require(session.rounds.last?.last)
        #expect(!session.needsRest(after: final))
    }

    @Test func echecConserveSansAugmentation() throws {
        let push = try templates()[0]
        let session = Store.startSession(from: push, deload: false, in: context)
        let entry = session.ordered[0]
        for set in entry.sets {
            set.reps = entry.repMax
            set.weight = 60
            set.completedAt = .now
        }
        let last = try #require(entry.ordered.last)
        last.difficulty = "Difficile"
        last.muscleFailure = true
        try Store.finish(session, in: context)
        let exercise = try #require(entry.exercise)
        let saved = Store.lastPerformance(of: exercise)
        #expect(saved.sets.last?.muscleFailure == true)
        #expect(Store.advice(for: entry, performed: saved) == .keep(weight: 60))
        let next = Store.startSession(from: push, deload: false, in: context)
        #expect(next.ordered[0].sets.allSatisfy { $0.difficulty == nil && $0.muscleFailure == nil })
    }
}
