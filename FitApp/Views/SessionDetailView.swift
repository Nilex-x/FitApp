import SwiftData
import SwiftUI

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    /// Séances similaires terminées avant celle-ci, la plus récente d'abord.
    @State private var similar: [WorkoutSession] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let duration = session.duration {
                    Text("Durée : \(formatDurationMinutes(duration))").card()
                }
                if !similar.isEmpty {
                    NavigationLink {
                        WorkoutComparisonView(session: session, candidates: similar)
                    } label: {
                        Label("Comparer", systemImage: "arrow.left.arrow.right").frame(minHeight: 44)
                    }
                }
                if let feeling = session.feeling {
                    Text("Ressenti : \(feeling)").card()
                }
                if let note = session.note {
                    Text(note).card()
                }
                ForEach(session.ordered.filter { $0.sets.contains { $0.completedAt != nil } }) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.exercise?.name ?? "").font(.headline)
                        ForEach(entry.ordered.filter { $0.completedAt != nil }) { set in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(set.title) · " + (set.weight.map { "\(formatWeight($0)) kg × " } ?? "") + "\(set.reps) reps")
                                if !set.effortDescription.isEmpty {
                                    Text(set.effortDescription).font(.subheadline)
                                        .foregroundStyle(set.muscleFailure == true ? Theme.alert : Theme.secondary)
                                }
                            }
                        }
                    }
                    .card()
                }
                Button("Supprimer la séance", role: .destructive) { confirmDelete = true }
                    .frame(minHeight: 44)
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(session.name)
        .onAppear {
            similar = Array(Store.finishedSessions(since: .distantPast, before: session.startedAt, in: context)
                .lazy.filter { $0.isSimilar(to: session) }.prefix(30))
        }
        .confirmationDialog("Supprimer définitivement cette séance ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                dismiss()
                context.delete(session)
                context.saveReporting()
            }
        }
    }
}
