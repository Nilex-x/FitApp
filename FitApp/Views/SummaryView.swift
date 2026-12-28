import SwiftData
import SwiftUI

/// Bilan : conseil de charge par exercice et ressenti global.
struct SummaryView: View {
    let session: WorkoutSession
    let close: () -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        let entries = session.ordered.filter { !$0.done.isEmpty }
        ScrollView {
            VStack(spacing: 14) {
                if entries.isEmpty {
                    Text("Aucune série validée : la séance ne sera pas enregistrée.").card()
                } else {
                    Text("\(formatSetCount(entries.reduce(0) { $0 + $1.done.count })) · \(Int(Date.now.timeIntervalSince(session.startedAt) / 60)) min")
                        .font(.title3.bold()).card()
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.exercise?.name ?? "").font(.headline)
                            Text(advice(entry)).foregroundStyle(Theme.accent)
                        }
                        .card()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ressenti").font(.headline)
                        HStack {
                            ForEach(["facile", "correct", "dur"], id: \.self) { value in
                                Button { session.feeling = value } label: {
                                    Text(value.capitalized)
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .foregroundStyle(session.feeling == value ? Theme.background : Theme.text)
                                        .background(session.feeling == value ? Theme.accent : Theme.background,
                                                    in: .rect(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .card()
                }
                PrimaryButton(title: entries.isEmpty ? "Fermer" : "Enregistrer") {
                    close()
                    let start = session.startedAt, end = Date.now
                    if Store.finish(session, in: context, now: end) {
                        Task { await HealthService.saveWorkout(start: start, end: end) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Bilan")
    }

    private func advice(_ entry: SessionExercise) -> String {
        if session.isDeload { return "Décharge : reprends ensuite tes charges habituelles" }
        // Les séries non faites comptent dans le total prévu.
        return Store.advice(for: entry, performed: entry.done, plannedSets: entry.sets.count).message
    }
}
