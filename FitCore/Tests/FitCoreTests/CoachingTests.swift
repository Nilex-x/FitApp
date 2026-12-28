import Foundation
import Testing
@testable import FitCore

@Suite struct CoachingTests {
    private func session(_ day: Double, _ weight: Double) -> ExerciseSession {
        ExerciseSession(date: Date(timeIntervalSince1970: day * 86_400), name: "Push", isDeload: false,
                        sets: [PerformedSet(weight: weight, reps: 6)])
    }

    @Test func leSensEtLesSourcesViennentDuCode() {
        let up = CoachFacts.progress(exercise: "Couché", history: [60, 60, 60, 60, 65, 70].enumerated().map { session(Double($0.offset), $0.element) })
        #expect(up[0].text.hasPrefix("En hausse"))
        #expect(up[0].sources.count == 6)
        #expect(up.allSatisfy { !$0.sources.isEmpty && !$0.rule.isEmpty })
        let flat = CoachFacts.progress(exercise: "Couché", history: (0..<5).map { session(Double($0), 60) })
        #expect(flat[0].text.hasPrefix("Stagnation"))
        #expect(CoachFacts.progress(exercise: "Couché", history: [session(0, 60)])[0].id == "progress.short")
    }

    @Test func unNombreInventeEstRefuse() {
        let facts = [Fact(id: "a", text: "Tonnage : 1\u{202F}250,5 kg en 3 séances.", rule: "")]
        #expect(NumberGuard.accepts("Tu as soulevé 1250,5 kg sur 3 séances, ton 1RM suit.", facts: facts))
        #expect(!NumberGuard.accepts("Tu as soulevé 1300 kg.", facts: facts))
    }

    @Test func lesAlternativesEvitentLeMaterielPrisEtLesExclus() {
        func c(_ id: String, _ equipment: String, favorite: Bool = false, avoided: Bool = false, done: Double? = nil) -> Alternatives.Candidate {
            .init(id: id, name: id, equipment: equipment, mechanic: "compound", favorite: favorite, avoided: avoided,
                  lastDone: done.map { Date(timeIntervalSince1970: $0) })
        }
        let ranked = Alternatives.rank([c("barre", "Barre"), c("mal", "Poulie", avoided: true), c("neuf", "Machine"),
                                        c("fait", "Haltères", done: 10), c("aime", "Poulie", favorite: true)],
                                       mechanic: "compound", busy: ["Barre"])
        #expect(ranked.map(\.id) == ["aime", "fait", "neuf"])
    }

    private var plan: [SessionFit.Item] {
        [.init(id: 0, name: "Couché", muscles: ["Pectoraux"], sets: 4, rest: 180, isolation: false),
         .init(id: 1, name: "Militaire", muscles: ["Épaules"], sets: 4, rest: 150, isolation: false),
         .init(id: 2, name: "Latérales", muscles: ["Épaules"], sets: 4, rest: 90, isolation: true),
         .init(id: 3, name: "Triceps", muscles: ["Triceps"], sets: 4, rest: 90, isolation: true),
         .init(id: 4, name: "Écarté", muscles: ["Pectoraux"], sets: 3, rest: 90, isolation: true)]
    }

    @Test func raccourcirGardeLePremierEtJamaisMoinsDeDeuxSeries() {
        let result = SessionFit.fit(plan, minutes: 30)
        #expect(result.after < result.before && result.after <= 1800 && result.reached)
        #expect(result.items[0] == plan[0])
        #expect(result.items.allSatisfy { $0.sets >= 2 && $0.rest >= 60 })
        #expect(!result.changes.isEmpty)
        #expect(SessionFit.fit(plan, minutes: 180).changes.isEmpty)
        let impossible = SessionFit.fit(plan, minutes: 1)
        #expect(!impossible.reached && impossible.items[0].sets == 4)
    }

    @Test func unSupersetAnnuleNEstPasAnnonce() {
        let items: [SessionFit.Item] = [
            .init(id: 0, name: "Couché", muscles: ["Pectoraux"], sets: 4, rest: 180, isolation: false),
            .init(id: 1, name: "Curl", muscles: ["Biceps"], sets: 4, rest: 90, isolation: true),
            .init(id: 2, name: "Écarté", muscles: ["Pectoraux"], sets: 4, rest: 90, isolation: true)]
        let result = SessionFit.fit(items, minutes: 1)
        #expect(result.removed == [2])
        #expect(!result.changes.contains { $0.text.contains("en superset") })
    }

    @Test func laRegleCompteLesSeancesVraimentComparees() {
        let facts = CoachFacts.progress(exercise: "Couché", history: (0..<4).map { session(Double($0), 60) })
        #expect(facts[0].rule.contains("de la séance précédente"))
    }
}
