import FitCore
import Foundation
import FoundationModels
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite(.serialized) struct CoachDataTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
    }

    private func push() throws -> WorkoutTemplate {
        try #require(try context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.position)])).first)
    }

    private func finish(at time: Date) throws {
        let session = Store.startSession(from: try push(), deload: false, in: context, now: time)
        for set in session.ordered[0].workSets {
            set.weight = 60
            set.reps = 8
            set.completedAt = time
        }
        try Store.finish(session, in: context, now: time + 3000)
    }

    @Test func chaqueFaitADesSourcesEtSaRegle() throws {
        let now = Date.now
        for day in 1...5 { try finish(at: now - Double(day) * 3600) }
        let exercise = try #require(Store.practisedExercises(context).first)
        let facts = Store.progressFacts(exercise) + Store.recordFacts(context) + Store.neglectedFacts(context)
            + Store.weekFacts(context, containing: now - 3600)
        #expect(!facts.isEmpty)
        #expect(facts.allSatisfy { !$0.rule.isEmpty })
        #expect(Store.progressFacts(exercise).allSatisfy { !$0.sources.isEmpty })
        #expect(Coach.exercise(in: "Est-ce que je progresse au couché barre ?", among: [exercise]) === exercise)
        #expect(Coach.exercise(in: "Et mes mollets ?", among: [exercise]) == nil)
    }

    @Test func lesTroisIndisponibilitesSontExpliquees() {
        let reasons = [SystemLanguageModel.Availability.UnavailableReason.deviceNotEligible,
                       .appleIntelligenceNotEnabled, .modelNotReady].compactMap { Coach.reason(for: .unavailable($0)) }
        #expect(Set(reasons).count == 3 && Coach.reason(for: .available) == nil)
    }

    @Test func unExerciceAEviterNEstPlusPropose() throws {
        let exercise = try #require(try push().ordered[0].exercise)
        let first = try #require(Store.alternatives(for: exercise, in: context).first)
        try Store.exercise(for: first, in: context).preference = "avoid"
        #expect(!Store.alternatives(for: exercise, in: context).contains { $0.id == first.id })
        #expect(Store.alternatives(for: exercise, busy: ["Barre"], in: context).allSatisfy { $0.equipmentName != "Barre" })
        let backup = try Backup.decode(Store.backup(from: context).encoded())
        #expect(backup.exercises.contains { $0.preference == "avoid" })
    }

    @Test func adapterNeToucheNiLeProgrammeNiLesSeriesPrevues() throws {
        let template = try push()
        let before = template.ordered.map { [$0.sets, $0.restSeconds] }
        let proposal = Store.adaptation(template, minutes: 30, unavailable: ["Barre"], keepFirst: false,
                                        supersets: true, deload: false, in: context)
        #expect(proposal.plan.after < proposal.plan.before && !proposal.notes.isEmpty)
        let session = try Store.start(proposal, from: template, deload: false, in: context)
        #expect(session.ordered.count == proposal.plan.items.count)
        #expect(session.ordered.map(\.sets.count) == proposal.plan.items.map(\.sets))
        #expect(session.ordered.allSatisfy { $0.exercise?.equipment != "Barre" })
        #expect(session.ordered.contains { ($0.plannedSets ?? 0) > $0.sets.count })
        #expect(template.ordered.map { [$0.sets, $0.restSeconds] } == before)
    }
}
