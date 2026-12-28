import FitCore
import SwiftData
import SwiftUI

/// Ordre, ajout et retrait des exercices de la séance en cours.
struct OrganizeSessionView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(session.blocks, id: \.first?.persistentModelID) { block in
                        VStack(alignment: .leading, spacing: 8) {
                            if block.count > 1 {
                                Text("SUPERSET").font(.caption.bold()).foregroundStyle(Theme.accent)
                            }
                            ForEach(block) { entry in row(entry) }
                        }
                    }
                    .onMove { Store.moveBlocks(of: session, from: $0, to: $1, in: context) }
                    .listRowBackground(Theme.card)
                } footer: {
                    Text("Ces changements ne concernent que cette séance. Les séries validées sont conservées.")
                }
                Button("Ajouter un exercice", systemImage: "plus") { adding = true }
                    .frame(minHeight: 44)
                    .listRowBackground(Theme.card)
            }
            .environment(\.editMode, .constant(.active))
            .screenBackground()
            .navigationTitle("Organiser")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("OK") { dismiss() } }
            .sheet(isPresented: $adding) {
                ExercisePickerView { Store.addExercise($0, to: session, in: context) }
            }
        }
    }

    private func row(_ entry: SessionExercise) -> some View {
        let done = entry.sets.count { $0.completedAt != nil }
        let remaining = entry.sets.count - done
        return HStack {
            VStack(alignment: .leading) {
                Text(entry.exercise?.name ?? "Exercice")
                Text("\(done) / \(formatSetCount(entry.sets.count))")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer()
            if remaining > 0 {
                Menu {
                    Button("Ajouter une série", systemImage: "plus") { Store.addSet(to: entry, in: context) }
                    if Store.canRemoveSet(of: entry) {
                        Button("Retirer une série", systemImage: "minus") { Store.removeLastSet(of: entry, in: context) }
                    }
                    Button(done == 0 ? "Retirer l’exercice" : "Retirer les séries restantes",
                           systemImage: "trash", role: .destructive) {
                        Store.removeRemaining(of: entry, in: context)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Modifier \(entry.exercise?.name ?? "l’exercice")")
            } else {
                Button("Ajouter une série à \(entry.exercise?.name ?? "l’exercice")", systemImage: "plus") {
                    Store.addSet(to: entry, in: context)
                }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
                .frame(width: 44, height: 44)
            }
        }
    }
}

/// Choix d'un exercice parmi les miens ou dans la bibliothèque.
struct ExercisePickerView: View {
    let choose: (Exercise) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @AppStorage(Equipment.key) private var equipment = ""
    @State private var mine = true

    private func matches(_ name: String) -> Bool { search.isEmpty || name.localizedStandardContains(search) }

    var body: some View {
        let used = Set(exercises.compactMap { Catalog.entry(forKey: $0.key)?.id })
        NavigationStack {
            List {
                if !equipment.isEmpty {
                    Toggle("Seulement mon matériel", isOn: $mine).listRowBackground(Theme.card)
                }
                Section("Mes exercices") {
                    ForEach(exercises.filter { matches($0.name) }) { exercise in
                        Button(exercise.name) { pick(exercise) }
                    }
                }
                .listRowBackground(Theme.card)
                Section("Bibliothèque (noms en anglais)") {
                    ForEach(Catalog.entries.filter {
                        !used.contains($0.id) && matches($0.name) && (!mine || Equipment.allows($0.equipmentName))
                    }) { entry in
                        Button(entry.name) {
                            do { pick(try Store.exercise(for: entry, in: context)) }
                            catch { SaveErrors.shared.message = error.localizedDescription }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .foregroundStyle(Theme.text)
            .screenBackground()
            .navigationTitle("Ajouter un exercice")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Chercher")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
    }

    private func pick(_ exercise: Exercise) {
        choose(exercise)
        dismiss()
    }
}

extension Exercise {
    /// « Siège 4 · Poignée corde », vide si rien n'est noté.
    var settingsSummary: String {
        [("Siège", seat), ("Dossier", backrest), ("Poignée", handle), ("Poulie", pulley), ("Machine", machineID)]
            .compactMap { label, value in value.map { "\(label) \($0)" } }
            .joined(separator: " · ")
    }
}

/// Note et réglages de machine d'un exercice.
struct ExerciseSettingsView: View {
    let exercise: Exercise
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Réglages de la machine") {
                    field("Siège", \.seat)
                    field("Dossier", \.backrest)
                    field("Poignée", \.handle)
                    field("Poulie", \.pulley)
                    field("Numéro ou nom de la machine", \.machineID)
                }
                .listRowBackground(Theme.card)
                Section {
                    Picker("Progression", selection: Binding(get: { exercise.strategy }, set: {
                        exercise.progression = $0.rawValue
                    })) {
                        ForEach(ProgressionStrategy.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } footer: {
                    Text(exercise.strategy.rule)
                }
                .listRowBackground(Theme.card)
                Section("Note") {
                    TextField("Note personnelle", text: text(\.note), axis: .vertical).lineLimit(3...8)
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("OK") { dismiss() } }
        }
        .onDisappear { context.saveReporting() }
    }

    private func field(_ label: String, _ path: ReferenceWritableKeyPath<Exercise, String?>) -> some View {
        LabeledContent(label) {
            TextField("—", text: text(path)).multilineTextAlignment(.trailing)
                .accessibilityLabel(label)
        }
    }

    private func text(_ path: ReferenceWritableKeyPath<Exercise, String?>) -> Binding<String> {
        Binding(get: { exercise[keyPath: path] ?? "" },
                set: { exercise[keyPath: path] = $0.isEmpty ? nil : $0 })
    }
}
