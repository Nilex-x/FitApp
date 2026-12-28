import FitCore
import SwiftData
import SwiftUI

struct CoachView: View {
    let openSession: WorkoutSession?
    let present: (WorkoutSession) -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var allTemplates: [WorkoutTemplate]
    @State private var question = ""
    @State private var answer: Answer?
    @State private var message: String?
    @State private var working = false
    @State private var practised: [Exercise] = []

    struct Answer: Identifiable, Hashable {
        let id = UUID()
        var title: String
        var facts: [Fact]
        static func == (a: Answer, b: Answer) -> Bool { a.id == b.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let reason = Coach.unavailableReason {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Rédaction automatique désactivée").font(.headline).foregroundStyle(Theme.alert)
                            Text("\(reason) Tous les calculs restent disponibles.").font(.subheadline)
                        }
                        .card()
                    }
                    questionCard
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Bilan de la semaine").font(.headline)
                        NavigationLink {
                            WeekReviewView()
                        } label: {
                            Label("Voir le bilan", systemImage: "calendar").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                    .card()
                    adaptCard
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Exercices").font(.headline)
                        Menu {
                            ForEach(templateExercises) { exercise in
                                Button(exercise.name) { alternative = exercise }
                            }
                        } label: {
                            Label("Alternatives à un exercice", systemImage: "arrow.triangle.swap")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        NavigationLink {
                            CoachPreferencesView()
                        } label: {
                            Label("Préférences", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                    .card()
                    Text("Sur l’appareil. Rien n’est envoyé à un serveur.").font(.caption).foregroundStyle(Theme.secondary)
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Coach")
            .navigationDestination(item: $answer) { FactsView(title: $0.title, facts: $0.facts) }
            .sheet(item: $alternative) { AlternativesView(exercise: $0, apply: nil) }
            .onAppear { practised = Store.practisedExercises(context) }
        }
    }

    @State private var alternative: Exercise?

    private var templateExercises: [Exercise] {
        var seen = Set<String>()
        return (allTemplates.active.flatMap { $0.ordered.compactMap(\.exercise) } + practised)
            .filter { !$0.muscles.isEmpty && seen.insert($0.key).inserted }
            .sorted { $0.name < $1.name }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Poser une question").font(.headline)
            Menu {
                ForEach(practised) { exercise in Button(exercise.name) { show(exercise) } }
                if practised.isEmpty { Text("Termine une séance d’abord") }
            } label: {
                Label("Est-ce que je progresse ?", systemImage: "chart.line.uptrend.xyaxis")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            Button("Quels muscles je néglige ?") { showMuscles() }
                .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.bordered)
            Button("Mes derniers records") { showRecords() }
                .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.bordered)
            if Coach.isAvailable {
                TextField("Ou avec tes mots", text: $question)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit { ask() }
                if working { ProgressView() }
            }
            if let message { Text(message).font(.subheadline).foregroundStyle(Theme.alert) }
        }
        .card()
    }

    private func show(_ exercise: Exercise) {
        message = nil
        answer = Answer(title: exercise.name, facts: Store.progressFacts(exercise))
    }

    private func showMuscles() {
        message = nil
        answer = Answer(title: "Muscles négligés", facts: Store.neglectedFacts(context))
    }

    private func showRecords() {
        message = nil
        answer = Answer(title: "Records", facts: Store.recordFacts(context))
    }

    private func ask() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !working else { return }
        working = true
        message = nil
        Task {
            defer { working = false }
            do {
                switch try await Coach.classify(text) {
                case .progress:
                    if let exercise = Coach.exercise(in: text, among: practised) { show(exercise) }
                    else { message = "Quel exercice ? Choisis-le dans « Est-ce que je progresse ? »." }
                case .muscles: showMuscles()
                case .records: showRecords()
                case .week: answer = Answer(title: "Ma semaine", facts: Store.weekFacts(context))
                case .medical: message = Coach.medicalAnswer
                case .other: message = "Je sais répondre sur ta progression, tes muscles, tes records et ta semaine."
                }
            } catch {
                message = "Le modèle n’a pas pu répondre. Utilise les boutons ci-dessus."
            }
        }
    }

    private var adaptCard: some View {
        let today = Store.template(on: .now, allTemplates.active, days: (try? context.fetch(FetchDescriptor<PlannedDay>())) ?? [])
        return VStack(alignment: .leading, spacing: 10) {
            Text("Adapter la séance du jour").font(.headline)
            if openSession != nil {
                Text("Une séance est déjà en cours : termine-la ou abandonne-la d’abord.")
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            } else if let template = today ?? allTemplates.active.first {
                NavigationLink {
                    AdaptSessionView(template: template, present: present)
                } label: {
                    Label("Moins de temps ou matériel pris", systemImage: "timer").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Text(today == nil ? "Rien de prévu aujourd’hui : \(template.name)." : template.name)
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }
}
