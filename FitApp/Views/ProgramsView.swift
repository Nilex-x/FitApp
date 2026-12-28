import FitCore
import SwiftData
import SwiftUI

private let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]
private func weekdayName(_ day: Int) -> String {
    ["Dim", "Lun", "Mar", "Mer", "Jeu", "Ven", "Sam"][day - 1]
}

struct ProgramsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var templates: [WorkoutTemplate]
    @State private var path: [WorkoutTemplate] = []
    @State private var toDelete: WorkoutTemplate?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(templates) { template in
                    NavigationLink(value: template) {
                        VStack(alignment: .leading) {
                            Text(template.name).font(.title3.bold())
                            Text("\(template.exercises.count) exercice\(template.exercises.count > 1 ? "s" : "") · \(formatSetCount(template.exercises.reduce(0) { $0 + $1.sets }))")
                                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                            Text(template.weekdays.isEmpty ? "Sans jour fixe" : weekdayOrder.filter(template.weekdays.contains).map(weekdayName).joined(separator: " · "))
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(Theme.card)
                    .swipeActions {
                        Button("Supprimer") { toDelete = template }.tint(.red)
                    }
                }
            }
            .screenBackground()
            .navigationTitle("Programmes")
            .navigationDestination(for: WorkoutTemplate.self) { TemplateEditorView(template: $0) }
            .toolbar {
                Button("Nouveau", systemImage: "plus") {
                    let template = WorkoutTemplate(
                        name: "Nouvelle séance", weekdays: [],
                        position: (templates.map(\.position).max() ?? -1) + 1
                    )
                    context.insert(template)
                    context.saveReporting()
                    path.append(template)
                }
            }
            .confirmationDialog("Supprimer ce programme ? Ton carnet est conservé.",
                                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                                titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    if let toDelete { context.delete(toDelete) }
                    toDelete = nil
                    context.saveReporting()
                }
            }
        }
    }
}

struct TemplateEditorView: View {
    @Bindable var template: WorkoutTemplate
    @Environment(\.modelContext) private var context
    @State private var adding = false

    var body: some View {
        List {
            Section("Nom") {
                TextField("Nom", text: $template.name)
            }
            .listRowBackground(Theme.card)

            Section("Jours") {
                HStack(spacing: 4) {
                    ForEach(weekdayOrder, id: \.self) { day in
                        let selected = template.weekdays.contains(day)
                        Button {
                            if selected { template.weekdays.removeAll { $0 == day } }
                            else { template.weekdays.append(day) }
                        } label: {
                            Text(weekdayName(day)).font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(selected ? Theme.background : Theme.text)
                                .background(selected ? Theme.accent : Theme.background, in: .rect(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listRowBackground(Theme.card)

            Section("Exercices") {
                ForEach(template.ordered) { item in
                    NavigationLink {
                        TemplateExerciseView(item: item)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.exercise?.name ?? "")
                            Text("\(item.sets)×\(item.repMin)-\(item.repMax) · \(formatDuration(Double(item.restSeconds)))"
                                 + (item.supersetGroup == nil ? "" : " · superset"))
                                .font(.caption).foregroundStyle(Theme.secondary)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .onMove { source, destination in
                    var items = template.ordered
                    items.move(fromOffsets: source, toOffset: destination)
                    renumber(items)
                }
                .onDelete { offsets in
                    var items = template.ordered
                    for index in offsets { context.delete(items[index]) }
                    items.remove(atOffsets: offsets)
                    renumber(items)
                }
                Button("Ajouter un exercice", systemImage: "plus") { adding = true }
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .navigationTitle(template.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(isPresented: $adding) { ExercisePicker(template: template) }
    }

    private func renumber(_ items: [TemplateExercise]) {
        let groups = Superset.normalize(items.map(\.supersetGroup))
        for (index, item) in items.enumerated() {
            item.position = index
            item.supersetGroup = groups[index]
        }
        context.saveReporting()
    }
}

struct TemplateExerciseView: View {
    @Bindable var item: TemplateExercise

    var body: some View {
        Form {
            Section {
                Stepper("Séries : \(item.sets)", value: $item.sets, in: 1...10)
                Stepper("Reps min : \(item.repMin)", value: $item.repMin, in: 1...item.repMax)
                Stepper("Reps max : \(item.repMax)", value: $item.repMax, in: item.repMin...50)
                Stepper("Repos : \(formatDuration(Double(item.restSeconds)))", value: $item.restSeconds, in: 0...600, step: 15)
            }
            .listRowBackground(Theme.card)

            if let exercise = item.exercise {
                IncrementSection(exercise: exercise)
            }

            if let items = item.template?.ordered, let index = items.firstIndex(where: { $0 === item }),
               index + 1 < items.count {
                Section {
                    Toggle("En superset avec \(items[index + 1].exercise?.name ?? "le suivant")", isOn: Binding(
                        get: { Superset.links(items.map(\.supersetGroup))[index] },
                        set: { linked in
                            var links = Superset.links(items.map(\.supersetGroup))
                            links[index] = linked
                            for (other, group) in zip(items, Superset.groups(fromLinks: links)) {
                                other.supersetGroup = group
                            }
                        }
                    ))
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle(item.exercise?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct IncrementSection: View {
    @Bindable var exercise: Exercise

    var body: some View {
        Section("Palier de charge") {
            Picker("Palier", selection: $exercise.increment) {
                ForEach(Array(Set([1, 2.5, 5, exercise.increment])).sorted(), id: \.self) {
                    Text("+\(formatWeight($0)) kg").tag($0)
                }
            }
            .pickerStyle(.segmented)
        }
        .listRowBackground(Theme.card)
    }
}

private struct ExercisePicker: View {
    let template: WorkoutTemplate
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var equipment = "Machine"
    @State private var muscle = "Pectoraux"

    var body: some View {
        NavigationStack {
            List {
                let name = search.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty, !exercises.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                    Section("Nouvel exercice") {
                        Picker("Matériel", selection: $equipment) {
                            ForEach(["Barre", "Haltères", "Machine", "Poulie", "Élastique", "Poids du corps"], id: \.self) { Text($0) }
                        }
                        Picker("Muscle principal", selection: $muscle) {
                            ForEach(Catalog.allMuscles, id: \.self) { Text($0) }
                        }
                        Button("Créer « \(name) »") {
                            let exercise = Exercise(
                                key: "perso-\(UUID().uuidString)", name: name, muscles: [muscle], equipment: equipment,
                                increment: equipment == "Haltères" ? 1 : 2.5
                            )
                            context.insert(exercise)
                            add(exercise)
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                ForEach(exercises.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { exercise in
                    Button(exercise.name) { add(exercise) }
                        .frame(minHeight: 44)
                        .foregroundStyle(Theme.text)
                        .listRowBackground(Theme.card)
                }
                if !name.isEmpty {
                    let used = Set(exercises.compactMap { Catalog.entry(forKey: $0.key)?.id })
                    Section("Bibliothèque") {
                        ForEach(Catalog.entries.filter { !used.contains($0.id) && $0.name.localizedStandardContains(name) }) { entry in
                            Button(entry.name) {
                                if let exercise = try? Store.exercise(for: entry, in: context) { add(exercise) }
                            }
                            .frame(minHeight: 44)
                            .foregroundStyle(Theme.text)
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Chercher ou créer")
            .navigationTitle("Ajouter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Annuler") { dismiss() } }
        }
    }

    private func add(_ exercise: Exercise) {
        Store.append(exercise, to: template, in: context)
        dismiss()
    }
}
