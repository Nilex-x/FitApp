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
                ForEach(session.ordered.filter { !$0.done.isEmpty }) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.exercise?.name ?? "").font(.headline)
                        ForEach(Array(entry.done.enumerated()), id: \.offset) { index, set in
                            Text("\(index + 1).  \(formatWeight(set.weight)) kg × \(set.reps)")
                                .foregroundStyle(Theme.secondary)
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
