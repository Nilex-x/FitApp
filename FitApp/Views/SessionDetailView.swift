import SwiftData
import SwiftUI

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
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
        .confirmationDialog("Supprimer définitivement cette séance ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                dismiss()
                context.delete(session)
                context.saveReporting()
            }
        }
    }
}
