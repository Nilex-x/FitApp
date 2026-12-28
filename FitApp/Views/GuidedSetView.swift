import FitCore
import SwiftData
import SwiftUI

struct GuidedSetView: View {
    let entry: SessionExercise
    let set: SetEntry
    /// Dernière séance de l'exercice, pour la recommandation.
    let performance: Store.Performance
    let previous: PerformedSet?
    /// Exercice ou série qui suit celle-ci.
    let upNext: String?
    /// Saisie rapide : la difficulté est repliée et facultative.
    let quick: Bool
    let changeWeight: @MainActor (Double?) -> Void
    @Environment(\.modelContext) private var context
    @State private var counting = false
    @State private var editingSettings = false
    var editing: FocusState<Bool>.Binding

    var body: some View {
        let increment = entry.exercise?.increment ?? 2.5
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text((set.isWarmup ? "Échauffement" : "Série \(set.position + 1) sur \((entry.sets.map(\.position).max() ?? 0) + 1)") +
                     (entry.supersetGroup == nil ? "" : " · Superset"))
                    .font(.headline).foregroundStyle(Theme.accent)
                Text(entry.exercise?.name ?? "Exercice").font(.title.bold())
                if !set.isWarmup { SetKindMenu(set: set) }
                Text("Objectif \(entry.repMin)–\(entry.repMax) reps · Repos \(formatDuration(Double(entry.restSeconds)))")
                    .foregroundStyle(Theme.secondary)
                if let previous {
                    Text("Dernière fois · " + (previous.weight.map { "\(formatWeight($0)) kg × " } ?? "") +
                         "\(previous.reps) reps" + (previous.muscleFailure ? " · Échec musculaire" : ""))
                        .font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            RecommendationCard(entry: entry, previous: performance)
            VStack(spacing: 10) {
                Text(entry.exercise?.equipment == "Haltères" ? "Charge par haltère (kg)" : "Charge (kg)")
                    .font(.subheadline)
                HStack {
                    adjust("minus", "Moins lourd") { changeWeight(set.weight.map { max(0, $0 - increment) }) }
                    TextField("kg", value: Binding(get: { set.weight }, set: { changeWeight($0) }),
                              format: .number.locale(Locale(identifier: "fr_FR")))
                        .keyboardType(.decimalPad).focused(editing)
                        .multilineTextAlignment(.center).font(.title2.bold())
                    adjust("plus", "Plus lourd") { changeWeight((set.weight ?? 0) + increment) }
                }
                Divider()
                Text(set.setKind == .isometric ? "Secondes tenues"
                     : set.setKind == .unilateral ? "Répétitions par côté" : "Répétitions réussies").font(.subheadline)
                HStack {
                    adjust("minus", "Une rep de moins") { update(max(0, set.reps - 1)) }
                    Text("\(set.reps)").font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit().frame(maxWidth: .infinity)
                        .accessibilityLabel("\(set.reps) répétitions réussies")
                    adjust("plus", "Une rep de plus") { update(set.reps + 1) }
                }
                Button(counting ? "Répétition faite  +1" : "Compter depuis la première rep") {
                    update(counting ? set.reps + 1 : 1)
                    counting = true
                }
                .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                .background(Theme.accent.opacity(0.1), in: .rect(cornerRadius: 14))
            }.card()
            if quick {
                DisclosureGroup(set.effortDescription.isEmpty ? "Noter la difficulté (facultatif)" : set.effortDescription) {
                    EffortEditor(set: set)
                }
                .card()
            } else {
                EffortEditor(set: set).card()
            }
            if let upNext {
                Text(upNext).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            if let exercise = entry.exercise {
                illustration(of: exercise)
            }
        }
        .padding()
        .sheet(isPresented: $editingSettings) {
            if let exercise = entry.exercise { ExerciseSettingsView(exercise: exercise) }
        }
    }

    @ViewBuilder
    private func illustration(of exercise: Exercise) -> some View {
        let catalog = Catalog.entry(forKey: exercise.key)
        let steps = Catalog.french[exercise.key]?.steps ?? catalog?.instructions ?? []
        VStack(alignment: .leading, spacing: 10) {
            if let catalog, catalog.images > 0 {
                HStack(spacing: 8) {
                    ForEach(0..<min(2, catalog.images), id: \.self) { index in
                        CatalogImage(url: catalog.imageURL(index), maxPixel: 600) { ProgressView() }
                            .frame(maxWidth: .infinity, maxHeight: 120)
                            .clipShape(.rect(cornerRadius: 12))
                    }
                }
                .accessibilityHidden(true)
            }
            if !exercise.settingsSummary.isEmpty {
                Text(exercise.settingsSummary).font(.subheadline.weight(.semibold))
            }
            if let note = exercise.note {
                Text(note).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            Button("Réglages et note", systemImage: "slider.horizontal.3") { editingSettings = true }
                .frame(minHeight: 44)
            if !steps.isEmpty {
                DisclosureGroup("Consignes") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            Text("\(index + 1). \(step)").frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .card()
    }

    private func update(_ count: Int) {
        set.reps = min(10_000, count)
        context.saveReporting()
    }

    private func adjust(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.headline).frame(width: 50, height: 46)
                .background(Theme.background, in: .rect(cornerRadius: 14))
        }.accessibilityLabel(label)
    }
}

struct EffortEditor: View {
    let set: SetEntry
    @Environment(\.modelContext) private var context
    @AppStorage("detailedRIR") private var detailedRIR = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Difficulté de la série").font(.headline)
            HStack(spacing: 6) {
                ForEach(SetEffort.allCases, id: \.self) { effort in
                    let selected = set.difficulty == effort.rawValue
                    Button {
                        set.difficulty = effort.rawValue
                        context.saveReporting()
                    } label: {
                        Text(effort.rawValue).font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(selected ? Theme.background : Theme.text)
                            .background(selected ? Theme.accent : Theme.background, in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Toggle("Échec musculaire", isOn: Binding(get: { set.muscleFailure == true }, set: {
                set.muscleFailure = $0
                if $0 { set.rir = nil }
                context.saveReporting()
            }))
            if detailedRIR, set.muscleFailure != true {
                Picker("Répétitions en réserve (RIR)", selection: Binding(get: { set.rir }, set: {
                    set.rir = $0
                    context.saveReporting()
                })) {
                    Text("Non noté").tag(Int?.none)
                    ForEach(0...5, id: \.self) { Text($0 == 5 ? "5 ou plus" : "\($0)").tag(Int?.some($0)) }
                }
                .frame(minHeight: 44)
            }
            if set.muscleFailure == true {
                Text("Note uniquement les répétitions réussies, sans compter la tentative ratée.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
    }
}

/// Type d'une série de travail, modifiable pendant la séance.
struct SetKindMenu: View {
    let set: SetEntry
    @Environment(\.modelContext) private var context

    var body: some View {
        Menu {
            ForEach(SetKind.allCases, id: \.self) { kind in
                Button(kind.label) { Store.setKind(kind, of: set, in: context) }
            }
        } label: {
            Label("Série \(set.setKind.label.lowercased())", systemImage: "tag")
                .font(.subheadline).frame(minHeight: 44)
        }
        .accessibilityLabel("Type de la \(set.title.lowercased()) : \(set.setKind.label)")
    }
}
