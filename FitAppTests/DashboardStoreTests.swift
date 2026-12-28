import FitCore
import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite struct DashboardStoreTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let calendar = Calendar.isoWeek

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func templates() throws -> [WorkoutTemplate] {
        try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)]))
    }

    private func days() throws -> [PlannedDay] { try context.fetch(FetchDescriptor<PlannedDay>()) }

    private func finished(_ template: WorkoutTemplate, at date: Date, minutes: Double, weight: Double = 60) throws -> WorkoutSession {
        let session = Store.startSession(from: template, deload: false, in: context, now: date)
        for set in session.ordered[0].ordered {
            set.weight = weight
            set.completedAt = date
        }
        try Store.finish(session, in: context, now: date.addingTimeInterval(minutes * 60))
        return session
    }

    @Test func uneExceptionDateePasseAvantLePlanning() throws {
        let all = try templates()
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!
        #expect(Store.template(on: monday, all, days: [])?.name == "Push")
        try Store.setPlan(20261228, workout: nil, in: context)
        #expect(Store.template(on: monday, all, days: try days()) == nil)
        try Store.setPlan(20261228, workout: "Legs", in: context)
        #expect(Store.template(on: monday, all, days: try days())?.name == "Legs")
        #expect(try days().count == 1)
    }

    @Test func lesJoursEcoulesSontFigesSansReconstituerLePasse() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
        Store.freezePlan(in: context, now: monday, defaults: defaults)
        #expect(try days().isEmpty)
        Store.freezePlan(in: context, now: monday + 2 * 86_400, defaults: defaults)
        #expect(try days().map(\.day).sorted() == [20261221, 20261222])
        #expect(try days().first { $0.day == 20261221 }?.workout == "Push")
    }

    @Test func dureeEstimeeEtRecordApresTroisSeances() throws {
        let push = try templates()[0]
        #expect(Store.estimatedDuration(of: push, in: context).1 == false)
        for index in 0..<3 {
            _ = try finished(push, at: Date(timeIntervalSince1970: Double(index) * 86_400), minutes: Double(50 + index))
        }
        #expect(Store.estimatedDuration(of: push, in: context) == (51 * 60, true))
        let record = try finished(push, at: Date(timeIntervalSince1970: 10 * 86_400), minutes: 55, weight: 70)
        #expect(Store.newRecords(in: record).map(\.record) == [.weight(70, reps: 6)])
        #expect(record.templateID == push.uid && push.uid != nil)
    }

    @Test func objectifsPlanningEtProgrammeSurviventALaSauvegarde() throws {
        let push = try templates()[0]
        _ = try finished(push, at: Date(timeIntervalSince1970: 1000), minutes: 50)
        try Store.setGoal("Dos", Goal(minimum: 12, maximum: 22), in: context)
        try Store.setPlan(20261231, workout: nil, in: context)
        try context.save()
        let backup = try Backup.decode(Store.backup(from: context).encoded())

        let target = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(target.mainContext)
        try Store.restore(backup, into: target.mainContext)
        #expect(Store.goals(in: target.mainContext)["Dos"] == Goal(minimum: 12, maximum: 22))
        #expect(try target.mainContext.fetch(FetchDescriptor<PlannedDay>()).map(\.day) == [20261231])
        let session = try #require(try target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first)
        let restored = try target.mainContext.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.name == "Push" }
        #expect(session.templateID != nil && session.templateID == restored?.uid)

        // Une ancienne sauvegarde ne touche ni aux objectifs ni au planning.
        var old = backup
        old.goals = nil
        old.plannedDays = nil
        try Store.restore(old, into: target.mainContext)
        #expect(Store.goals(in: target.mainContext)["Dos"]?.minimum == 12)
    }
}
