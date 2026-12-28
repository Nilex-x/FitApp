import FitCore
import SwiftData
import SwiftUI

/// Les faits calculés, et le texte du modèle quand il est disponible.
struct FactsView: View {
    let title: String
    let facts: [Fact]
    @State private var text: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let text {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(text)
                        Text("Rédigé par le modèle à partir des faits ci-dessous, qui font foi.")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                    .card()
                }
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(fact.text)
                        NavigationLink("D’où ça vient ?") { SourcesView(fact: fact) }
                            .font(.subheadline).frame(minHeight: 44)
                    }
                    .card()
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: facts.map(\.text)) {
            text = nil
            // Sans modèle, refus ou erreur : les faits seuls suffisent.
            if Coach.isAvailable { text = try? await Coach.write(facts) }
        }
    }
}

struct SourcesView: View {
    let fact: Fact

    var body: some View {
        List {
            Section("Règle appliquée") { Text(fact.rule) }.listRowBackground(Theme.card)
            if fact.sources.isEmpty {
                Text("Aucune série à montrer.").listRowBackground(Theme.card)
            }
            ForEach(Array(fact.sources.enumerated()), id: \.offset) { _, source in
                Section(source.label) {
                    ForEach(Array(source.lines.enumerated()), id: \.offset) { Text($0.element) }
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle("D’où ça vient ?")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WeekReviewView: View {
    @Environment(\.modelContext) private var context
    @State private var offset = 0
    @State private var facts: [Fact] = []

    private var date: Date { Calendar.isoWeek.date(byAdding: .weekOfYear, value: offset, to: .now)! }

    var body: some View {
        let week = Calendar.isoWeek.dateInterval(of: .weekOfYear, for: date)!
        VStack(spacing: 0) {
            HStack {
                Button("Semaine d’avant", systemImage: "chevron.left") { offset -= 1 }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
                Spacer()
                Text("\(week.start.formatted(.dateTime.day().month())) – \(week.end.addingTimeInterval(-1).formatted(.dateTime.day().month()))")
                Spacer()
                Button("Semaine d’après", systemImage: "chevron.right") { offset += 1 }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    .disabled(offset >= 0)
            }
            .padding(.horizontal)
            FactsView(title: "Bilan", facts: facts)
        }
        .screenBackground()
        .task(id: offset) { facts = Store.weekFacts(context, containing: date) }
    }
}

/// Remplaçants : liste calculée par le code ; le modèle peut en désigner un.
struct AlternativesView: View {
    let exercise: Exercise
    /// Nil quand on consulte hors séance.
    let apply: ((Exercise) -> Void)?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var busy: Set<String> = []
    @State private var entries: [CatalogEntry] = []
    @State private var advised: CatalogEntry?

    var body: some View {
        NavigationStack {
            List {
                Section("Qu’est-ce qui est pris ?") {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(["Barre", "Haltères", "Poulie", "Machine"], id: \.self) { name in
                                Button(name) { busy.formSymmetricDifference([name]) }
                                    .buttonStyle(.bordered)
                                    .tint(busy.contains(name) ? Theme.accent : Theme.secondary)
                                    .accessibilityAddTraits(busy.contains(name) ? .isSelected : [])
                                    .frame(minHeight: 44)
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
                if entries.isEmpty { Text("Rien avec ton matériel pour ce muscle.").listRowBackground(Theme.card) }
                ForEach(entries.prefix(30)) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        NavigationLink {
                            ExerciseDetailView(exercise: nil, entry: entry)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(entry.name)
                                Text(entry.equipmentName + (advised?.id == entry.id ? " · conseillé par le modèle" : ""))
                                    .font(.caption)
                                    .foregroundStyle(advised?.id == entry.id ? Theme.accent : Theme.secondary)
                            }
                        }
                        if let apply {
                            Button("Utiliser \(entry.name)") {
                                do {
                                    apply(try Store.exercise(for: entry, in: context))
                                    dismiss()
                                } catch {
                                    SaveErrors.shared.message = error.localizedDescription
                                }
                            }
                            .buttonStyle(.borderless)
                            .frame(minHeight: 44)
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .navigationTitle("Alternatives · \(exercise.muscles.first ?? "")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { dismiss() } }
            .task(id: busy) {
                entries = Store.alternatives(for: exercise, busy: busy, in: context)
                advised = nil
                guard Coach.isAvailable, entries.count > 1 else { return }
                advised = try? await Coach.advise(replacing: exercise.name, among: entries)
            }
        }
    }
}

struct AdaptSessionView: View {
    let template: WorkoutTemplate
    let present: (WorkoutSession) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("usualMinutes") private var usual = 0
    @AppStorage("deloadStart") private var deloadStart = 0.0
    @State private var minutes = 0
    @State private var unavailable: Set<String> = []
    @State private var keepFirst = true
    @State private var supersets = true
    @State private var proposal: Store.Adaptation?
    @State private var error: String?

    private var deload: Bool {
        Deload.isActive(start: deloadStart > 0 ? Date(timeIntervalSince1970: deloadStart) : nil, now: .now)
    }

    var body: some View {
        Form {
            Section("Temps disponible") {
                Stepper("\(minutes) minutes", value: $minutes, in: 15...180, step: 5)
            }
            .listRowBackground(Theme.card)
            Section("Indisponible aujourd’hui") {
                ForEach(["Barre", "Haltères", "Poulie", "Machine"], id: \.self) { name in
                    Toggle(name, isOn: Binding(get: { unavailable.contains(name) },
                                               set: { _ in unavailable.formSymmetricDifference([name]) }))
                }
            }
            .listRowBackground(Theme.card)
            Section {
                Toggle("Garder le premier exercice tel quel", isOn: $keepFirst)
                Toggle("Supersets permis", isOn: $supersets)
                Button("Proposer une version") { propose() }.frame(minHeight: 44)
            } footer: {
                Text("Le programme enregistré ne change pas.")
            }
            .listRowBackground(Theme.card)
            if let proposal {
                Section("Proposition") {
                    Text("≈ \(Int((proposal.plan.before / 60).rounded())) min → ≈ \(Int((proposal.plan.after / 60).rounded())) min")
                        .font(.title3.bold())
                    ForEach(proposal.notes, id: \.self) { Text($0) }
                    ForEach(Array(proposal.plan.changes.enumerated()), id: \.offset) { Text($0.element.text) }
                    if proposal.notes.isEmpty && proposal.plan.changes.isEmpty { Text("La séance tient déjà dans ce temps.") }
                    if !proposal.plan.reached {
                        Text("Impossible de tenir dans \(minutes) minutes : voici la version la plus courte.")
                            .foregroundStyle(Theme.alert)
                    }
                    Text("Estimation : 40 s par série plus le repos.").font(.caption).foregroundStyle(Theme.secondary)
                    Button("Démarrer cette version") { start(proposal) }
                        .frame(minHeight: 44)
                        .disabled(proposal.plan.items.isEmpty)
                }
                .listRowBackground(Theme.card)
            }
            if let error { Text(error).foregroundStyle(Theme.alert) }
        }
        .screenBackground()
        .navigationTitle("Adapter \(template.name)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard minutes == 0 else { return }
            let estimate = Store.estimatedDuration(of: template, in: context).0 / 60
            minutes = min(180, max(15, usual > 0 ? usual : Int((estimate / 5).rounded()) * 5))
        }
        .onChange(of: [String(minutes), unavailable.sorted().joined(), String(keepFirst), String(supersets)]) {
            proposal = nil
        }
    }

    private func propose() {
        proposal = Store.adaptation(template, minutes: minutes, unavailable: unavailable, keepFirst: keepFirst,
                                    supersets: supersets, deload: deload, in: context)
    }

    private func start(_ proposal: Store.Adaptation) {
        do {
            let session = try Store.start(proposal, from: template, deload: deload, in: context)
            dismiss()
            present(session)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CoachPreferencesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @AppStorage("usualMinutes") private var usual = 0

    var body: some View {
        Form {
            Section {
                Stepper(usual == 0 ? "D’après tes séances" : "\(usual) minutes",
                        value: Binding(get: { usual }, set: { usual = $0 < 15 ? 0 : $0 }),
                        in: 0...180, step: 15)
            } header: {
                Text("Durée habituelle d’une séance")
            }
            .listRowBackground(Theme.card)
            Section {
                NavigationLink("Mon matériel") { EquipmentView() }
                NavigationLink("Objectifs par muscle") { GoalsView() }
            }
            .listRowBackground(Theme.card)
            Section {
                ForEach(exercises) { exercise in
                    Picker(exercise.name, selection: Binding(
                        get: { exercise.preference ?? "" },
                        set: { exercise.preference = $0.isEmpty ? nil : $0; context.saveReporting() })) {
                        Text("Neutre").tag("")
                        Text("★ Favori").tag("favorite")
                        Text("À éviter").tag("avoid")
                    }
                }
            } header: {
                Text("Exercices")
            } footer: {
                Text("« À éviter » retire l’exercice des suggestions, pas de la bibliothèque ni de tes programmes. Pour un autre exercice, ouvre sa fiche.")
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .navigationTitle("Préférences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
