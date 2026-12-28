import FitCore
import SwiftData
import SwiftUI

struct CoachView: View {
    @Query private var sessions: [WorkoutSession]
    @Query private var weights: [BodyWeight]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var summary: String?
    @State private var error: String?
    @State private var working = false
    @State private var replacing: Exercise?

    init() {
        let week = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: .now)!
        _sessions = Query(filter: Store.sessions(in: week))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let reason = Coach.unavailableReason {
                    ContentUnavailableView("Coach indisponible", systemImage: "sparkles", description: Text(reason))
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            summaryCard
                            replaceCard
                        }
                        .padding()
                    }
                }
            }
            .screenBackground()
            .navigationTitle("Coach")
            .sheet(item: $replacing) { ReplacementView(exercise: $0, apply: nil) }
        }
    }

    private var summaryCard: some View {
        let report = Store.weeklyReport(sessions: sessions, weights: weights)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Ma semaine").font(.headline)
            // Les chiffres affichés viennent du code, pas du modèle.
            ForEach(report.lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Theme.secondary) }
            if let summary { Text(summary) }
            if let error { Text(error).foregroundStyle(Theme.alert) }
            if working {
                ProgressView().frame(maxWidth: .infinity, minHeight: 52)
            } else {
                PrimaryButton(title: "Résumer ma semaine") {
                    working = true
                    error = nil
                    Task {
                        do { summary = try await Coach.summary(of: report) }
                        catch { self.error = Coach.message(for: error) }
                        working = false
                    }
                }
            }
        }
        .card()
    }

    private var replaceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Machine prise ?").font(.headline)
            Text("En séance, touche « Remplacer » sur l'exercice. Ici, tu peux chercher à l'avance.")
                .font(.subheadline).foregroundStyle(Theme.secondary)
            Menu {
                ForEach(exercises.filter { !$0.muscles.isEmpty }) { exercise in
                    Button(exercise.name) { replacing = exercise }
                }
            } label: {
                Label("Choisir un exercice", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .card()
    }
}

/// Propositions de remplacement. `apply` est nil quand on consulte hors séance.
struct ReplacementView: View {
    let exercise: Exercise
    let apply: ((Exercise) -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var suggestions: [Coach.Suggestion] = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let error {
                        Text(error).foregroundStyle(Theme.alert).card()
                        PrimaryButton(title: "Réessayer") { Task { await load() } }
                    } else if suggestions.isEmpty {
                        ProgressView("Le coach cherche…").padding(.top, 40)
                    }
                    ForEach(suggestions) { suggestion in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(suggestion.entry.name).font(.headline)
                            Text(suggestion.entry.equipmentName).font(.caption).foregroundStyle(Theme.secondary)
                            Text(suggestion.reason)
                            NavigationLink("Voir la fiche") {
                                ExerciseDetailView(exercise: nil, entry: suggestion.entry)
                            }
                            .frame(minHeight: 44)
                            if let apply {
                                PrimaryButton(title: "Utiliser cet exercice") {
                                    if let chosen = try? Store.exercise(for: suggestion.entry, in: context) {
                                        apply(chosen)
                                    }
                                    dismiss()
                                }
                            }
                        }
                        .card()
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Remplacer \(exercise.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { dismiss() } }
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        suggestions = []
        guard let muscle = exercise.muscles.first else { return }
        do {
            suggestions = try await Coach.replacements(
                for: exercise.name, muscle: muscle, equipment: exercise.equipment,
                catalogID: Catalog.entry(forKey: exercise.key)?.id
            )
        } catch {
            self.error = Coach.message(for: error)
        }
    }
}
