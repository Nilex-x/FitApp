import Testing
@testable import FitCore

@Suite struct WeeklyReportTests {
    @Test func faitsDeLaSemaine() {
        let report = WeeklyReport(sessions: 2, sets: 30, muscleSets: ["Dos": 12, "Biceps": 21],
                                  feelings: ["dur", "correct", "dur"], weightChange: 0.1)
        #expect(report.lines.contains("Muscles dans la cible de 10 à 20 séries : Dos"))
        #expect(report.lines.contains("Muscles au-dessus de 20 séries : Biceps"))
        #expect(report.lines.contains("Ressenti : correct 1 fois, dur 2 fois"))
        #expect(report.lines.contains("Poids : +0,1 kg par semaine, sous l'objectif"))
    }
}
