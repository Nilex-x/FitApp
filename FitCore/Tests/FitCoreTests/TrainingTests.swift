import Foundation
import Testing
@testable import FitCore

@Suite struct SetKindTests {
    private func set(_ kind: SetKind, _ weight: Double, _ reps: Int) -> PerformedSet {
        PerformedSet(weight: weight, reps: reps, kind: kind)
    }

    @Test func reglesParType() {
        let session = ExerciseSession(date: .now, name: "Push", isDeload: false, sets: [
            set(.normal, 60, 10), set(.dropset, 80, 5), set(.unilateral, 20, 10), set(.isometric, 100, 60),
        ])
        #expect(session.volume == 600 + 400 + 400)
        #expect(session.topWeight == 60)
        #expect(session.totalReps == 25)
        #expect(PersonalRecord.all(in: [session]).first?.set?.weight == 60)
    }

    @Test func unDropsetNeFaitPasMonterLaCharge() {
        let sets = [set(.normal, 60, 10), set(.normal, 60, 10), set(.normal, 60, 10), set(.dropset, 70, 3)]
        #expect(Progression.advice(sets: sets, plannedSets: 3, repMax: 10, repMin: 6, increment: 2.5)
                == .increase(weight: 62.5, reps: 6))
    }

    @Test func repartitionDesSeriesDuProgramme() {
        #expect(SetKind.plan(.dropset, sets: 2) == [.normal, .normal, .dropset])
        #expect(SetKind.plan(.amrap, sets: 3) == [.normal, .normal, .amrap])
        #expect(SetKind.plan(.unilateral, sets: 2) == [.unilateral, .unilateral])
    }
}

@Suite struct CycleTests {
    @Test func lesPourcentagesNeSeCumulentPas() {
        let week = CycleWeek(sets: -5, reps: 2, load: 5)
        #expect(week.apply(to: 100, step: 2.5) == 105)
        #expect(CycleWeek.reference(of: 105, load: 5, step: 2.5) == 100)
        #expect(week.setCount(3) == 1)
        #expect(week.repRange(6, 10) == (8, 12))
        #expect(CycleWeek().apply(to: 61, step: 2.5) == 61)
    }

    @Test func semaineDuCycle() {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        func day(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: month == 1 ? 2027 : 2026, month: month, day: day, hour: 12))!
        }
        let indexes = [day(12, 17), day(12, 20), day(12, 21), day(1, 4), day(1, 11)].map {
            CycleWeek.index(start: day(12, 17), now: $0, length: 4, calendar: calendar)
        }
        #expect(indexes == [0, 0, 1, 3, 0])
    }
}
