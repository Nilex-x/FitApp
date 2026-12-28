import Foundation
import Testing
@testable import FitCore

private func sets(_ weight: Double?, _ reps: [Int]) -> [PerformedSet] {
    reps.map { PerformedSet(weight: weight, reps: $0) }
}

private func advice(_ performed: [PerformedSet], increment: Double = 2.5) -> LoadAdvice {
    Progression.advice(sets: performed, plannedSets: 3, repMax: 10, repMin: 6, increment: increment)
}

@Suite struct ProgressionTests {
    @Test func toutEnHautDeFourchetteMonteLaCharge() {
        #expect(advice(sets(60, [10, 10, 10])) == .increase(weight: 62.5, reps: 6))
        #expect(advice(sets(20, [10, 11, 10]), increment: 1) == .increase(weight: 21, reps: 6))
    }
    @Test func uneSerieSousLeHautGardeLaCharge() {
        #expect(advice(sets(60, [10, 10, 9])) == .keep(weight: 60))
    }
    @Test func serieManquanteGardeLaCharge() {
        #expect(advice(sets(60, [10, 10])) == .keep(weight: 60))
    }
    @Test func serieAllegeeGardeLaChargeLaPlusLourde() {
        #expect(advice(sets(60, [10, 10]) + sets(55, [10])) == .keep(weight: 60))
    }
    @Test func sansChargeAucuneMontee() {
        #expect(advice(sets(nil, [10, 10, 10])) == .keep(weight: nil))
        #expect(advice([]) == .keep(weight: nil))
    }
    @Test func preremplissage() {
        let previous = [PerformedSet(weight: 60, reps: 10), PerformedSet(weight: 55, reps: 8)]
        #expect(Progression.prefill(previous: previous, count: 3, repMin: 6) == previous + [previous[1]])
        #expect(Progression.prefill(previous: [], count: 2, repMin: 6) == sets(nil, [6, 6]))
    }
}

@Suite struct RestTimerTests {
    let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func resteJusteApresUneLongueAbsence() {
        let timer = RestTimer(duration: 90, now: t0)
        #expect(timer.remaining(at: t0 + 30) == 60)
        #expect(timer.remaining(at: t0 + 600) == 0)
        #expect(timer.isFinished(at: t0 + 90))
    }
    @Test func ajustement() {
        var timer = RestTimer(duration: 90, now: t0)
        timer.adjust(by: 15, at: t0)
        #expect(timer.remaining(at: t0) == 105)
        timer.adjust(by: -200, at: t0)
        #expect(timer.isFinished(at: t0))
        timer.adjust(by: 15, at: t0 + 100)
        #expect(timer.remaining(at: t0 + 100) == 15)
    }
    @Test func pauseEtReprise() {
        var timer = RestTimer(duration: 90, now: t0)
        timer.pause(at: t0 + 30)
        #expect(timer.remaining(at: t0 + 500) == 60)
        #expect(!timer.isFinished(at: t0 + 500))
        timer.adjust(by: -15, at: t0 + 500)
        timer.resume(at: t0 + 500)
        #expect(timer.remaining(at: t0 + 510) == 35)
    }
    @Test func format() {
        #expect(formatDuration(90) == "1:30")
        #expect(formatDuration(4.2) == "0:05")
    }
}

@Suite struct SupersetTests {
    @Test func liensEtGroupes() {
        #expect(Superset.links([nil, 1, 1, nil]) == [false, true, false, false])
        #expect(Superset.groups(fromLinks: [true, true, false, true, false]) == [1, 1, 1, 2, 2])
        #expect(Superset.normalize([1, nil, 1]) == [nil, nil, nil])
    }
    @Test func reposApresLeDernierDuGroupe() {
        let groups: [Int?] = [1, 1]
        #expect(!Superset.startsRest(afterExercise: 0, setIndex: 0, groups: groups, setCounts: [3, 3]))
        #expect(Superset.startsRest(afterExercise: 1, setIndex: 0, groups: groups, setCounts: [3, 3]))
        #expect(Superset.startsRest(afterExercise: 0, setIndex: 2, groups: groups, setCounts: [3, 2]))
    }
}

@Suite struct DeloadTests {
    let t0 = Date(timeIntervalSince1970: 0)
    let day: TimeInterval = 86_400

    @Test func proposeeApresCinqSemaines() {
        #expect(!Deload.isDue(firstSession: nil, lastStart: nil, snoozedUntil: nil, now: t0))
        #expect(!Deload.isDue(firstSession: t0, lastStart: nil, snoozedUntil: nil, now: t0 + 34 * day))
        #expect(Deload.isDue(firstSession: t0, lastStart: nil, snoozedUntil: nil, now: t0 + 35 * day))
        #expect(!Deload.isDue(firstSession: t0, lastStart: nil, snoozedUntil: t0 + 40 * day, now: t0 + 36 * day))
        #expect(!Deload.isDue(firstSession: t0, lastStart: t0 + 35 * day, snoozedUntil: nil, now: t0 + 50 * day))
        #expect(Deload.isDue(firstSession: t0, lastStart: t0 + 35 * day, snoozedUntil: nil, now: t0 + 77 * day))
    }
    @Test func moitieDesSeries() {
        #expect(Deload.sets(for: 5) == 3)
        #expect(Deload.sets(for: 1) == 1)
    }
}

@Suite struct SeedTests {
    @Test func programme() {
        let workouts = SeedProgram.workouts
        #expect(workouts.map { $0.exercises.count } == [6, 9, 6])
        #expect(workouts.flatMap(\.weekdays).sorted() == [2, 3, 4, 5, 6, 7])
        let keys = workouts.flatMap { $0.exercises.map(\.key) }
        #expect(Set(keys).count == keys.count)
        let bench = workouts[0].exercises[0]
        #expect(bench.repMin == 6 && bench.repMax == 10 && bench.increment == 2.5 && bench.rest == 120)
        #expect(workouts[0].exercises[1].increment == 1)
        #expect(workouts[0].exercises[2].repMin == 9)
    }
}
