import FitCore
import SwiftData
import SwiftUI

struct GuidedSetView: View {
    let entry: SessionExercise
    let set: SetEntry
    let previous: PerformedSet?
    let changeWeight: @MainActor (Double?) -> Void
    let complete: () -> Void
    @Environment(\.modelContext) private var context
    @State private var counting = false
    var editing: FocusState<Bool>.Binding

    var body: some View {
        let increment = entry.exercise?.increment ?? 2.5
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Série \(set.position + 1) sur \((entry.sets.map(\.position).max() ?? 0) + 1)" +
                     (entry.supersetGroup == nil ? "" : " · Superset"))
                    .font(.headline).foregroundStyle(Theme.accent)
                Text(entry.exercise?.name ?? "Exercice").font(.title.bold())
                Text("Objectif \(entry.repMin)–\(entry.repMax) reps · Repos \(formatDuration(Double(entry.restSeconds)))")
                    .foregroundStyle(Theme.secondary)
                if let previous {
                    Text("Dernière fois · " + (previous.weight.map { "\(formatWeight($0)) kg × " } ?? "") +
                         "\(previous.reps) reps" + (previous.muscleFailure ? " · Échec musculaire" : ""))
                        .font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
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
                Text("Répétitions réussies").font(.subheadline)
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
            EffortEditor(set: set).card()
            if set.difficulty == nil {
                Label("Choisis la difficulté pour valider la série", systemImage: "hand.tap")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.card, in: .rect(cornerRadius: 16))
            } else {
                PrimaryButton(title: "Série terminée") {
                    editing.wrappedValue = false
                    complete()
                }
            }
        }
        .padding()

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
                context.saveReporting()
            }))
            if set.muscleFailure == true {
                Text("Note uniquement les répétitions réussies, sans compter la tentative ratée.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
    }
}
