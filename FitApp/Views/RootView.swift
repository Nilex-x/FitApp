import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil }) private var openSessions: [WorkoutSession]
    @State private var presented: WorkoutSession?

    var body: some View {
        TabView {
            Tab("Aujourd'hui", systemImage: "bolt.fill") {
                TodayView(openSession: openSessions.first) { presented = $0 }
            }
            Tab("Programmes", systemImage: "list.bullet.rectangle") { ProgramsView() }
            Tab("Exercices", systemImage: "dumbbell.fill") {
                ComingSoonView(title: "Exercices", phase: 2)
            }
            Tab("Progrès", systemImage: "chart.line.uptrend.xyaxis") {
                ComingSoonView(title: "Progrès", phase: 2)
            }
            Tab("Coach", systemImage: "sparkles") { ComingSoonView(title: "Coach", phase: 4) }
        }
        .fullScreenCover(item: $presented) { SessionView(session: $0) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await RestController.shared.clearIfFinished() } }
        }
    }
}

struct ComingSoonView: View {
    let title: String
    let phase: Int

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Bientôt", systemImage: "hammer", description: Text("Prévu en phase \(phase)."))
                .screenBackground()
                .navigationTitle(title)
        }
    }
}
