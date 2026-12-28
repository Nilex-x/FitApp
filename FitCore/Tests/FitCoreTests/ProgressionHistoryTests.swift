import Foundation
import Testing
@testable import FitCore

private func sets(_ weight: Double?, _ reps: [Int]) -> [PerformedSet] {
    reps.map { PerformedSet(weight: weight, reps: $0) }
}

private func session(_ day: Int, _ sets: [PerformedSet], deload: Bool = false) -> ExerciseSession {
    ExerciseSession(date: Date(timeIntervalSince1970: Double(day) * 86_400), name: "Push", isDeload: deload, sets: sets)
}

@Suite struct StrategyTests {
    private func recommend(_ strategy: ProgressionStrategy, _ performed: [PerformedSet]) -> Recommendation {
        Progression.recommend(strategy: strategy, sets: performed, plannedSets: 3, repMax: 10, repMin: 6, increment: 2.5)
    }

    @Test func lineaireMonteDesLeBasDeFourchette() {
        #expect(recommend(.linear, sets(60, [6, 7, 6])).advice == .increase(weight: 62.5, reps: 6))
        #expect(recommend(.double, sets(60, [6, 7, 6])).reason == .incomplete(successful: 0, planned: 3, reps: 10))
        #expect(recommend(.linear, sets(60, [6, 5, 6])).reason == .incomplete(successful: 2, planned: 3, reps: 6))
    }
    @Test func manuelleNeMonteJamais() {
        #expect(recommend(.manual, sets(60, [10, 10, 10])).advice == .keep(weight: 60))
    }
    @Test func lEchecBloqueChaqueStrategie() {
        let failed = sets(60, [10, 10]) + [PerformedSet(weight: 60, reps: 10, muscleFailure: true)]
        #expect(recommend(.double, failed).reason == .failure)
        #expect(recommend(.linear, failed).advice == .keep(weight: 60))
    }
}

@Suite struct RecordTests {
    @Test func recordsDatesEtPremiereFois() {
        let records = PersonalRecord.all(in: [
            session(2, sets(60, [8, 8])), session(1, sets(60, [8])), session(3, sets(40, [20])),
        ])
        #expect(records.map(\.kind) == [.weight, .reps, .volume])
        #expect(records[0].session.date == session(1, []).date)
        #expect(records[1].set == PerformedSet(weight: 40, reps: 20))
        #expect(records[2].session.volume == 960)
    }
    @Test func sansChargeSeulesLesRepsComptent() {
        #expect(PersonalRecord.all(in: [session(1, sets(nil, [12]))]).map(\.kind) == [.reps])
        #expect(PersonalRecord.all(in: []).isEmpty)
    }
}

@Suite struct TrendTests {
    private func trend(_ weights: [Double], deloadLast: Bool = false) -> Trend? {
        Trend.detect(weights.enumerated().map {
            session($0.offset, sets($0.element, [8]), deload: deloadLast && $0.offset == weights.count - 1)
        })
    }

    @Test func stagnationBaisseEtProgres() {
        #expect(trend([60, 60, 60, 60]) == .stagnation)
        #expect(trend([60, 55, 55, 55]) == .decline(8))
        #expect(trend([60, 60, 62.5, 65]) == nil)
    }
    @Test func tropPeuDeSeancesOuDecharge() {
        #expect(trend([60, 60, 60]) == nil)
        #expect(trend([60, 60, 60, 40], deloadLast: true) == nil)
    }
}
