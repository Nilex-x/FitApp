import FitCore
import SwiftData
import SwiftUI

/// Fiche : images, consignes, records et historique.
struct ExerciseDetailView: View {
    let exercise: Exercise?
    let entry: CatalogEntry?

    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var allTemplates: [WorkoutTemplate]
    private var templates: [WorkoutTemplate] { allTemplates.active }
    @State private var added: String?
    @State private var history: Store.History = []
    @State private var editingSettings = false

    private var muscles: [String] { exercise?.muscles ?? entry?.muscles ?? [] }
    private var steps: [String] {
        exercise.flatMap { Catalog.french[$0.key]?.steps } ?? entry?.instructions ?? []
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let entry, entry.images > 0 {
                    TabView {
                        ForEach(0..<entry.images, id: \.self) { index in
                            CatalogImage(url: entry.imageURL(index), maxPixel: 1200) { ProgressView() }
                                .clipShape(.rect(cornerRadius: 18))
                        }
                    }
                    .tabViewStyle(.page)
                    .frame(height: 260)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(muscles.isEmpty ? "Muscles non renseignés" : muscles.joined(separator: ", "))
                    Text(exercise?.equipment ?? entry?.equipmentName ?? "").foregroundStyle(Theme.secondary)
                }
                .card()
                if let exercise {
                    VStack(alignment: .leading, spacing: 8) {
                        if !exercise.settingsSummary.isEmpty { Text(exercise.settingsSummary) }
                        if let note = exercise.note { Text(note).foregroundStyle(Theme.secondary) }
                        Button("Réglages et note", systemImage: "slider.horizontal.3") { editingSettings = true }
                            .frame(minHeight: 44)
                        preferencePicker(exercise)
                    }
                    .card()
                    .sheet(isPresented: $editingSettings) { ExerciseSettingsView(exercise: exercise) }
                }
                if exercise == nil, let entry {
                    Menu("Préférence du coach", systemImage: "star") {
                        Button("★ Favori") { mark(entry, "favorite") }
                        Button("À éviter") { mark(entry, "avoid") }
                        Button("Neutre") { mark(entry, nil) }
                    }
                    .frame(minHeight: 44)
                }
                addMenu
                historySection(history)
                if !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Consignes").font(.headline)
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            Text("\(index + 1). \(step)")
                        }
                    }
                    .card()
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(exercise?.name ?? entry?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { history = exercise.map(Store.history) ?? [] }
    }

    private func preferencePicker(_ exercise: Exercise) -> some View {
        Picker("Préférence du coach", selection: Binding(
            get: { exercise.preference ?? "" },
            set: { exercise.preference = $0.isEmpty ? nil : $0; context.saveReporting() })) {
            Text("Neutre").tag("")
            Text("★ Favori").tag("favorite")
            Text("À éviter").tag("avoid")
        }
        .pickerStyle(.segmented)
    }

    private func mark(_ entry: CatalogEntry, _ preference: String?) {
        do {
            try Store.exercise(for: entry, in: context).preference = preference
            context.saveReporting()
        } catch {
            SaveErrors.shared.message = error.localizedDescription
        }
    }

    private var addMenu: some View {
        VStack(spacing: 4) {
            Menu {
                ForEach(templates) { template in
                    Button(template.name) { add(to: template) }
                }
            } label: {
                Label("Ajouter à un programme", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            if let added { Text("Ajouté à \(added)").font(.caption).foregroundStyle(Theme.accent) }
        }
    }

    private func add(to template: WorkoutTemplate) {
        var target = exercise
        if target == nil, let entry { target = try? Store.exercise(for: entry, in: context) }
        guard let target else { return }
        Store.append(target, to: template, in: context)
        added = template.name
    }

    @ViewBuilder
    private func historySection(_ history: Store.History) -> some View {
        if !history.isEmpty {
            if let trend = Trend.detect(history) { TrendLabel(trend: trend).card() }
            RecordsCard(history: history)

            ExerciseChart(history: history)

            VStack(alignment: .leading, spacing: 8) {
                Text("Historique").font(.headline)
                if history.count >= 2 {
                    NavigationLink {
                        SessionComparisonView(history: history)
                    } label: {
                        Label("Comparer deux séances", systemImage: "arrow.left.arrow.right")
                            .frame(minHeight: 44)
                    }
                }
                ForEach(history.reversed(), id: \.date) { item in
                    VStack(alignment: .leading) {
                        Text("\(item.date.formatted(.dateTime.day().month().year())) · \(item.name)"
                             + (item.isDeload ? " (décharge)" : ""))
                        Text(item.sets.map(formatSet).joined(separator: "  /  "))
                            .font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .card()
        }
    }
}
