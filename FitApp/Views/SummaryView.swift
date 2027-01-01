import SwiftData
import SwiftUI

/// Bilan : conseil de charge par exercice et ressenti global.
struct SummaryView: View {
    let session: WorkoutSession
    let close: () -> Void
    @Environment(\.modelContext) private var context
    @State private var saveError: String?
    @State private var records: [String] = []

    var body: some View {
        let entries = session.ordered.filter { !$0.done.isEmpty }
        ScrollView {
            VStack(spacing: 14) {
                if entries.isEmpty {
                    Text("Aucune série validée : la séance ne sera pas enregistrée.").card()
                } else {
                    let count = entries.reduce(0) { $0 + $1.done.count }
                    let minutes = max(0, Int(Date.now.timeIntervalSince(session.startedAt) / 60))
                    WorkoutBanner(title: session.name, subtitle: "\(formatSetCount(count)) · \(minutes == 0 ? "< 1" : String(minutes)) min") {
                        Label("\(entries.count) exercice\(entries.count > 1 ? "s" : "") réalisé\(entries.count > 1 ? "s" : "")", systemImage: "checkmark.circle.fill")
                            .font(.headline).foregroundStyle(Theme.accent)
                    }
                    if !records.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Nouveau record", systemImage: "star.fill").font(.headline).foregroundStyle(Theme.accent)
                            ForEach(records, id: \.self) { Text($0) }
                        }
                        .card()
                    }
                    Text("Pour la prochaine séance")
                        .font(.title3.bold()).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.exercise?.name ?? "").font(.headline)
                            ForEach(entry.ordered.filter { $0.completedAt != nil && !$0.effortDescription.isEmpty }) { set in
                                Text("\(set.title) · \(set.reps) reps · \(set.effortDescription)")
                                    .font(.subheadline).foregroundStyle(set.muscleFailure == true ? Theme.alert : Theme.secondary)
                            }
                            Text(advice(entry)).foregroundStyle(Theme.accent)
                        }
                        .card()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Note de séance").font(.headline)
                        TextField("Facultatif", text: Binding(get: { session.note ?? "" },
                                                              set: { session.note = $0.isEmpty ? nil : $0 }),
                                  axis: .vertical)
                            .lineLimit(2...6)
                    }
                    .card()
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
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: entries.isEmpty ? "Fermer" : "Enregistrer") {
                if entries.isEmpty { discard() } else { record() }
            }
            .padding().background(.ultraThinMaterial)
        }
        .screenBackground()
        .navigationTitle("Bilan")
        .onAppear {
            records = Store.newRecords(in: session).map { "\($0.exercise.name) : \(recordMessage($0.record))" }
        }
        .sensoryFeedback(.success, trigger: records) { _, new in !new.isEmpty }
        .alert("La séance n'est pas enregistrée",
               isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("Réessayer") { Task { record() } }
            Button("Plus tard", role: .cancel) {}
        } message: {
            Text("Tes séries sont toujours là. \(saveError ?? "")")
        }
    }

    /// L'écran ne se ferme et Santé n'est écrit qu'une fois la séance enregistrée.
    private func record() {
        let start = session.startedAt, end = Date.now, name = session.name
        do {
            let kept = try Store.finish(session, in: context, now: end)
            close()
            if kept {
                LocalBackups.shared.snapshot(context, reason: "Après séance")
                ExternalBackup.shared.runInBackground(context)
                if HealthService.isEnabled {
                    Task { await HealthSync.shared.send(name: name, start: start, end: end) }
                }
            }
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// Séance vide : l'écran se ferme avant la suppression, pour ne plus afficher l'objet supprimé.
    private func discard() {
        close()
        do { try Store.finish(session, in: context) } catch { SaveErrors.shared.message = error.localizedDescription }
    }

    private func advice(_ entry: SessionExercise) -> String {
        if session.isDeload { return "Semaine allégée : reprends ensuite tes charges habituelles" }
        // Les séries non faites comptent dans le total prévu.
        let recommendation = Store.recommendation(for: entry, performed: .init(
            sets: entry.reference, plannedSets: entry.plannedSets, repMin: entry.repMin, repMax: entry.repMax))
        if recommendation.reason == .failure { return "Échec noté · pas de hausse de charge proposée" }
        if recommendation.strategy == .manual { return "Progression manuelle" }
        if recommendation.reason == .noWeight { return "Vise \(entry.repMax) répétitions par série la prochaine fois." }
        return "\(recommendation.advice.message)\n\(recommendation.explanation)"
    }
}
