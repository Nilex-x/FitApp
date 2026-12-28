import Foundation
import Testing
@testable import FitCore

private var calendar: Calendar {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

private func history(_ date: Date, _ weight: Double?, _ reps: Int, deload: Bool = false) -> ExerciseSession {
    ExerciseSession(date: date, name: "Push", isDeload: deload, sets: [PerformedSet(weight: weight, reps: reps)])
}

@Suite struct DashboardTests {
    @Test func dureeMedianeOuDAprescLeProgramme() {
        #expect(SessionDuration.median([3600, 3000]) == nil)
        #expect(SessionDuration.median([3600, 20_000, 3000, 3300]) == 3300)
        #expect(SessionDuration.median([10, 20, 30, 40, 50, 9000]) == 30)
        #expect(SessionDuration.fromPlan([(sets: 3, rest: 80)]) == 360)
    }

    @Test func etatDUnJour() {
        #expect(DayStatus.of(done: true, planned: false, isPast: true) == .done)
        #expect(DayStatus.of(done: false, planned: true, isPast: true) == .missed)
        #expect(DayStatus.of(done: false, planned: true, isPast: false) == .planned)
        #expect(DayStatus.of(done: false, planned: false, isPast: true) == .rest)
        #expect(DayStatus.of(done: false, planned: nil, isPast: true) == .unknown)
        #expect(calendar.dayKey(day(2026, 12, 28)) == 20261228)
    }

    @Test func semainesIncompletesEtDechargeHorsMoyenne() {
        func session(_ date: Date, _ sets: Int, deload: Bool = false) -> WeekVolume.Session {
            .init(date: date, isDeload: deload, entries: [(["Dos"], sets)])
        }
        // La décharge commencée un jeudi marque sa semaine.
        let sessions = [session(day(2026, 12, 1), 4), session(day(2026, 12, 8), 10),
                        session(day(2026, 12, 17), 2, deload: true), session(day(2026, 12, 28), 6)]
        let weeks = WeekVolume.series(sessions, weeks: 8, firstSession: day(2026, 12, 1),
                                      now: day(2026, 12, 29), calendar: calendar)
        #expect(weeks.map(\.counts) == [false, true, false, false, false])
        #expect(weeks[2].isDeload && !weeks[3].hasSession && weeks[4].isIncomplete)
        let average = WeekVolume.average(weeks)
        #expect(average.count == 1 && average.muscles == ["Dos": 10])
    }

    @Test func semaineA53EtPeriodeSansSeance() {
        let weeks = WeekVolume.series([], weeks: 3, firstSession: nil, now: day(2027, 1, 5), calendar: calendar)
        #expect(weeks.count == 3)
        #expect(calendar.component(.weekOfYear, from: weeks[1].start) == 53)
        #expect(WeekVolume.average(weeks).count == 0)
    }

    @Test func objectifs() {
        let goals = Goal.resolved(["Dos": Goal(minimum: 12, maximum: 22), "Biceps": Goal(minimum: 0, maximum: 0)])
        #expect(goals["Dos"]?.minimum == 12 && goals["Biceps"] == nil && goals["Triceps"] == .standard)
        #expect([0, 4, 6, 10, 21].map { Goal.standard.level($0) } == [.none, .underHalf, .overHalf, .reached, .above])
    }

    @Test func courbeInterrompueEtRegroupement() {
        let sessions = [history(day(2026, 10, 5), 60, 8), history(day(2026, 10, 7), 62.5, 6),
                        history(day(2026, 11, 20), 65, 5), history(day(2026, 11, 23), nil, 9)]
        let points = ChartPoint.series(sessions, metric: .weight, since: nil, grouping: .session, calendar: calendar)
        #expect(points.map(\.segment) == [0, 0, 1])
        let weekly = ChartPoint.series(sessions, metric: .reps, since: day(2026, 10, 1), grouping: .week,
                                       calendar: calendar)
        #expect(weekly.map(\.value) == [14, 5, 9])
    }

    @Test func nouveauxRecords() {
        let past = (1...3).map { history(day(2026, 12, $0), 60, 8) }
        #expect(NewRecord.detect(current: [PerformedSet(weight: 62.5, reps: 6)], history: past)
                == .weight(62.5, reps: 6))
        #expect(NewRecord.detect(current: [PerformedSet(weight: 60, reps: 9)], history: past)
                == .reps(9, weight: 60, previous: 8))
        #expect(NewRecord.detect(current: [PerformedSet(weight: 60, reps: 8)], history: past) == nil)
        #expect(NewRecord.detect(current: [PerformedSet(weight: 90, reps: 8)], history: Array(past.prefix(2))) == nil)
    }

    @Test func seancesSimilaires() {
        let id = UUID()
        #expect(SimilarSessions.match(template: (id, id), name: ("A", "B"), exercises: ([], [])))
        #expect(!SimilarSessions.match(template: (id, UUID()), name: ("A", "A"), exercises: ([], [])))
        #expect(SimilarSessions.match(template: (nil, id), name: ("A", "B"), exercises: (["a", "b", "c"], ["a", "b", "c", "d"])))
        #expect(!SimilarSessions.match(template: (nil, nil), name: ("A", "B"), exercises: (["a"], ["b"])))
    }
}
