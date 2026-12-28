import SwiftData
import SwiftUI

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var editing = false
    @State private var health = HealthSync.shared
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
                if let entry = health.entry(start: session.startedAt) {
                    HealthWriteRow(entry: entry).card()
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
                Button("Mettre à la corbeille", role: .destructive) { confirmDelete = true }
                    .frame(minHeight: 44)
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(session.name)
        .toolbar { Button("Corriger") { editing = true } }
        .sheet(isPresented: $editing) { SessionCorrectionView(session: session) }
        .onAppear {
            similar = Array(Store.finishedSessions(since: .distantPast, before: session.startedAt, in: context)
                .lazy.filter { $0.isSimilar(to: session) }.prefix(30))
        }
        .confirmationDialog("Mettre cette séance à la corbeille ? Tu pourras la restaurer pendant 30 jours. La copie dans Santé reste.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Mettre à la corbeille", role: .destructive) {
                dismiss()
                do { try Trash.shared.move(session, in: context) }
                catch { SaveErrors.shared.message = error.localizedDescription }
            }
        }
    }
}
