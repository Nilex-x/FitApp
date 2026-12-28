import Charts
import FitCore
import SwiftData
import SwiftUI

/// Fiche : images, consignes, records et historique.
struct ExerciseDetailView: View {
    let exercise: Exercise?
    let entry: CatalogEntry?

    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var templates: [WorkoutTemplate]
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
                    }
                    .card()
                    .sheet(isPresented: $editingSettings) { ExerciseSettingsView(exercise: exercise) }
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
    private func historySection(_ history: [(date: Date, sets: [PerformedSet])]) -> some View {
        if !history.isEmpty {
            let records = Records(sessions: history.map(\.sets))
            VStack(alignment: .leading, spacing: 6) {
                Text("Records").font(.headline)
                if let weight = records.maxWeight {
                    record("Charge max", "\(formatWeight(weight)) kg × \(records.repsAtMaxWeight ?? 0)")
                }
                if let max = records.estimatedMax { record("1RM estimé", "\(formatWeight((max * 2).rounded() / 2)) kg") }
                if let volume = records.bestSessionVolume { record("Meilleur volume", "\(formatWeight(volume)) kg") }
                if let reps = records.maxReps { record("Reps max", "\(reps)") }
            }
            .card()

            let points = history.compactMap { item in
                item.sets.compactMap(\.weight).max().map { (date: item.date, kg: $0) }
            }
            if points.count >= 2 {
                VStack(alignment: .leading) {
                    Text("Charge la plus lourde par séance").font(.headline)
                    Chart(points, id: \.date) { point in
                        LineMark(x: .value("Date", point.date), y: .value("kg", point.kg))
                        PointMark(x: .value("Date", point.date), y: .value("kg", point.kg))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 160)
                }
                .card()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Historique").font(.headline)
                ForEach(history.reversed(), id: \.date) { item in
                    VStack(alignment: .leading) {
                        Text(item.date, format: .dateTime.day().month().year())
                        Text(item.sets.map { "\(formatWeight($0.weight)) × \($0.reps)" }.joined(separator: "  ·  "))
                            .font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .card()
        }
    }

    private func record(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
    }
}
