import FoundationModels
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil }) private var openSessions: [WorkoutSession]
    @State private var presented: WorkoutSession?
    /// Une restauration remplace les programmes : leur navigation repart de zéro.
    @AppStorage("restoreCount") private var restoreCount = 0

    var body: some View {
        TabView {
            Tab("Aujourd'hui", systemImage: "bolt.fill") {
                TodayView(openSession: openSessions.first) { presented = $0 }
            }
            Tab("Programmes", systemImage: "list.bullet.rectangle") { ProgramsView().id(restoreCount) }
            Tab("Exercices", systemImage: "dumbbell.fill") { LibraryView() }
            Tab("Progrès", systemImage: "chart.line.uptrend.xyaxis") { StatsView() }
            // Appareil incompatible : l'onglet disparaît. Sinon l'écran explique quoi faire.
            if Coach.model.availability != .unavailable(.deviceNotEligible) {
                Tab("Coach", systemImage: "sparkles") { CoachView() }
            }
        }
        .saveErrorAlert()
        .task {
            do { try Store.ensureProgram(context) }
            catch { SaveErrors.shared.message = error.localizedDescription }
            Store.freezePlan(in: context)
        }
        .fullScreenCover(item: $presented) { SessionView(session: $0) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Store.freezePlan(in: context)
                Task { await RestController.shared.clearIfFinished() }
            }
        }
    }
}
