import FitCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Tous les programmes : activer, dupliquer, archiver, échanger.
struct ProgramListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Program.position) private var programs: [Program]
    @State private var importing = false
    @State private var file: ExportFile?
    @State private var exporting = false
    @State private var toDelete: Program?
    @State private var message: String?

    var body: some View {
        List {
            Section("Programmes") {
                ForEach(programs.filter { !$0.isArchived }) { row($0) }
            }
            .listRowBackground(Theme.card)
            let archived = programs.filter(\.isArchived)
            if !archived.isEmpty {
                Section("Archivés") { ForEach(archived) { row($0) } }
                    .listRowBackground(Theme.card)
            }
            Section {
                Button("Nouveau programme", systemImage: "plus") {
                    attempt { try Store.newProgram("Nouveau programme", in: context) }
                }
                Button("Importer un programme", systemImage: "square.and.arrow.down") { importing = true }
                if let message { Text(message) }
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .navigationTitle("Tous les programmes")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            attempt {
                try Store.importFile(try readProgramFile(result.get()), in: context)
                message = "Programme importé, non actif."
            }
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json,
                      defaultFilename: "FitApp-programme") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .confirmationDialog("Supprimer ce programme et ses séances ? Ton carnet est conservé.",
                            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                if let toDelete { Store.delete(toDelete, in: context) }
                toDelete = nil
            }
        }
    }

    private func row(_ program: Program) -> some View {
        HStack {
            NavigationLink {
                ProgramDetailView(program: program)
            } label: {
                VStack(alignment: .leading) {
                    Text(program.name).font(.headline)
                    Text((program.isActive ? "Actif · " : "")
                         + "\(program.templates.count) séance\(program.templates.count > 1 ? "s" : "")")
                        .font(.caption).foregroundStyle(program.isActive ? Theme.accent : Theme.secondary)
                }
            }
            Menu {
                if !program.isActive {
                    Button("Activer", systemImage: "checkmark.circle") { Store.activate(program, in: context) }
                }
                Button("Dupliquer", systemImage: "plus.square.on.square") {
                    attempt { try Store.duplicate(program, in: context) }
                }
                Button("Exporter", systemImage: "square.and.arrow.up") {
                    attempt {
                        file = ExportFile(data: try Store.export(program.ordered, name: program.name, cycle: program.cycle))
                        exporting = true
                    }
                }
                if !program.isActive {
                    Button(program.isArchived ? "Désarchiver" : "Archiver", systemImage: "archivebox") {
                        Store.archive(program, !program.isArchived, in: context)
                    }
                    Button("Supprimer", systemImage: "trash", role: .destructive) { toDelete = program }
                }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Actions de \(program.name)")
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { message = error.localizedDescription }
    }
}

private struct ProgramDetailView: View {
    @Bindable var program: Program
    @State private var created: WorkoutTemplate?

    var body: some View {
        VStack(spacing: 0) {
            TextField("Nom du programme", text: $program.name)
                .textFieldStyle(.roundedBorder).padding(.horizontal)
            ProgramTemplatesView(program: program) { created = $0 }
        }
        .screenBackground()
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $created) { TemplateEditorView(template: $0) }
    }
}

/// Un cycle répète ses semaines ; chacune ajoute ou retire séries, reps ou charge.
struct CycleView: View {
    let program: Program
    @Environment(\.modelContext) private var context
    @State private var weeks: [CycleWeek] = []

    var body: some View {
        Form {
            Section {
                Stepper(weeks.count > 1 ? "Durée : \(weeks.count) semaines" : "Pas de cycle", value: Binding(
                    get: { max(1, weeks.count) },
                    set: { count in
                        var new = Array(weeks.prefix(count))
                        while new.count < count { new.append(CycleWeek()) }
                        save(count > 1 ? new : [])
                    }), in: 1...8)
                if weeks.count > 1 {
                    Button("Repartir en semaine 1 cette semaine") {
                        program.cycleStart = .now
                        context.saveReporting()
                    }
                }
            } footer: {
                Text("Les séries, reps et charges s’ajoutent aux réglages de chaque exercice. La charge est un pourcentage de ta charge de référence, qui ne se cumule pas d’une semaine à l’autre. Les séances terminées ne changent jamais.")
            }
            .listRowBackground(Theme.card)
            ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                Section("Semaine \(index + 1)" + (program.currentWeek()?.index == index ? " · en cours" : "")) {
                    Stepper("Séries : \(signed(week.sets))", value: binding(index, \.sets), in: -5...5)
                    Stepper("Reps : \(signed(week.reps))", value: binding(index, \.reps), in: -6...6)
                    Stepper("Charge : \(week.load > 0 ? "+" : "")\(formatWeight(week.load)) %", value: binding(index, \.load), in: -30...30, step: 2.5)
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle("Cycle")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { weeks = program.cycle }
    }

    private func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }

    private func binding<T>(_ index: Int, _ path: WritableKeyPath<CycleWeek, T>) -> Binding<T> {
        Binding(get: { weeks.indices.contains(index) ? weeks[index][keyPath: path] : CycleWeek()[keyPath: path] },
                set: { value in
                    guard weeks.indices.contains(index) else { return }
                    var new = weeks
                    new[index][keyPath: path] = value
                    save(new)
                })
    }

    private func save(_ new: [CycleWeek]) {
        weeks = new
        program.cycle = new
        if new.isEmpty { program.cycleStart = nil } else if program.cycleStart == nil { program.cycleStart = .now }
        context.saveReporting()
    }
}

/// Le matériel dont on dispose, pour filtrer les alternatives et la bibliothèque.
struct EquipmentView: View {
    @AppStorage(Equipment.key) private var stored = ""

    var body: some View {
        let selected = Set(stored.split(separator: "|").map(String.init))
        Form {
            Section {
                ForEach(Equipment.all.filter { $0 != "Poids du corps" }, id: \.self) { name in
                    Toggle(name, isOn: Binding(get: { selected.contains(name) }, set: { on in
                        var new = selected
                        if on { new.insert(name) } else { new.remove(name) }
                        stored = new.sorted().joined(separator: "|")
                    }))
                }
            } footer: {
                Text("Rien de coché : tout est proposé. Le poids du corps l’est toujours.")
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .navigationTitle("Mon matériel")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Remplaçants sans modèle : même muscle principal, matériel disponible.
struct AlternativesView: View {
    let exercise: Exercise
    let apply: (Exercise) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let muscle = exercise.muscles.first ?? ""
        let entries = Coach.candidates(muscle: muscle, excluding: Catalog.entry(forKey: exercise.key)?.id,
                                       equipment: "Tous", limit: 30)
        NavigationStack {
            List {
                if entries.isEmpty { Text("Rien avec ton matériel pour ce muscle.") }
                ForEach(entries) { entry in
                    Button {
                        do {
                            apply(try Store.exercise(for: entry, in: context))
                            dismiss()
                        } catch {
                            SaveErrors.shared.message = error.localizedDescription
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(entry.name)
                            Text(entry.equipmentName).font(.caption).foregroundStyle(Theme.secondary)
                        }
                    }
                    .foregroundStyle(Theme.text)
                    .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .navigationTitle("Alternatives · \(muscle)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { dismiss() } }
        }
    }
}
