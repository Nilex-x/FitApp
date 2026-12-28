import FitCore
import SwiftData
import SwiftUI

struct SessionView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var rest = RestController.shared
    @State private var showRest = false
    @State private var showSummary = false
    @State private var confirmAbandon = false
    @State private var validations = 0
    @State private var replacing: SessionExercise?
    @FocusState private var typing: Bool
    /// Dernière performance par clé d'exercice : lue à l'ouverture et au remplacement,
    /// pas à chaque touche.
    @State private var previousByKey: [String: Store.Performance] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HeartRateBadge().frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(session.ordered) { entry in exerciseCard(entry) }
                    PrimaryButton(title: "Terminer la séance") {
                        Task { await rest.stop() }
                        showSummary = true
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle(session.isDeload ? "\(session.name) (décharge)" : session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Abandonner", systemImage: "trash", role: .destructive) { confirmAbandon = true }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { typing = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if rest.timer != nil { restBar }
                    // Masqué pendant la saisie pour laisser voir les séries.
                    if !typing { MiniPlayerView().padding(.horizontal) }
                }
            }
            .confirmationDialog("Abandonner la séance ? Les séries saisies seront perdues.",
                                isPresented: $confirmAbandon, titleVisibility: .visible) {
                Button("Abandonner", role: .destructive) {
                    Task { await rest.stop() }
                    dismiss()
                    context.delete(session)
                    context.saveReporting()
                }
            }
            .navigationDestination(isPresented: $showSummary) {
                SummaryView(session: session) { dismiss() }
            }
        }
        .sheet(isPresented: $showRest) { RestView() }
        .sheet(item: $replacing) { entry in
            if let exercise = entry.exercise {
                ReplacementView(exercise: exercise) { Store.replace(entry, with: $0, in: context) }
            }
        }
        .sensoryFeedback(.success, trigger: validations)
        .task(id: session.ordered.compactMap(\.exercise?.key)) {
            for exercise in session.exercises.compactMap(\.exercise) where previousByKey[exercise.key] == nil {
                previousByKey[exercise.key] = Store.lastPerformance(of: exercise)
            }
        }
        .saveErrorAlert()
    }

    private var restBar: some View {
        Button { showRest = true } label: {
            TimelineView(.rest(rest.timer)) { timeline in
                let left = rest.timer?.remaining(at: timeline.date) ?? 0
                HStack {
                    Image(systemName: "timer")
                    Text(left > 0 ? "Repos \(formatDuration(left))" : "Repos terminé").monospacedDigit()
                    Spacer()
                    Image(systemName: "chevron.up")
                }
                .font(.headline)
                .padding(.horizontal)
                .frame(minHeight: 52)
                .foregroundStyle(Theme.background)
                .background(left > 0 ? Theme.accent : Theme.alert, in: .rect(cornerRadius: 16))
                .padding(.horizontal)
            }
        }
        .buttonStyle(.plain)
    }

    private func exerciseCard(_ entry: SessionExercise) -> some View {
        let previous = entry.exercise.flatMap { previousByKey[$0.key] } ?? .init()
        let advice = Store.advice(for: entry, performed: previous)
        return VStack(alignment: .leading, spacing: 8) {
            if entry.supersetGroup != nil {
                Text("SUPERSET").font(.caption.bold()).foregroundStyle(Theme.accent)
            }
            HStack {
                Text(entry.exercise?.name ?? "").font(.headline)
                Spacer()
                if Coach.isAvailable, entry.exercise?.muscles.isEmpty == false,
                   entry.sets.contains(where: { $0.completedAt == nil }) {
                    Button("Remplacer (machine prise)", systemImage: "arrow.triangle.2.circlepath") { replacing = entry }
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
            }
            Text("\(entry.repMin)-\(entry.repMax) reps · repos \(formatDuration(Double(entry.restSeconds))) · RIR 1-3"
                 + (entry.exercise?.equipment == "Haltères" ? " · kg par haltère" : ""))
                .font(.caption).foregroundStyle(Theme.secondary)
            if !previous.sets.isEmpty, !session.isDeload {
                if case .increase(let weight, let reps) = advice {
                    Button {
                        for set in entry.sets where set.completedAt == nil {
                            set.weight = weight
                            set.reps = reps
                        }
                        context.saveReporting()
                    } label: {
                        Label("\(advice.message). Appliquer", systemImage: "arrow.up.circle.fill")
                            .font(.subheadline)
                            .frame(minHeight: 44)
                    }
                }
            }
            ForEach(entry.ordered) { set in
                SetRow(set: set, increment: entry.exercise?.increment ?? 2.5, typing: $typing,
                       changeWeight: { changeWeight(of: set, in: entry, to: $0) },
                       toggle: { toggle(set, in: entry) })
            }
        }
        .card()
    }

    /// Reporte la nouvelle charge sur les séries suivantes non faites qui avaient la même.
    private func changeWeight(of set: SetEntry, in entry: SessionExercise, to weight: Double?) {
        let old = set.weight
        for other in entry.sets where other.position > set.position && other.completedAt == nil && other.weight == old {
            other.weight = weight
        }
        set.weight = weight
        context.saveReporting()
    }

    private func toggle(_ set: SetEntry, in entry: SessionExercise) {
        typing = false
        if set.completedAt != nil {
            set.completedAt = nil
            context.saveReporting()
            return
        }
        set.completedAt = .now
        context.saveReporting()
        validations += 1
        let entries = session.ordered
        guard let index = entries.firstIndex(where: { $0 === entry }),
              Superset.startsRest(afterExercise: index, setIndex: set.position,
                                  groups: entries.map(\.supersetGroup), setCounts: entries.map { ($0.sets.map(\.position).max() ?? -1) + 1 })
        else { return }
        // Pas de repos après la toute dernière série.
        guard entry.restSeconds > 0,
              entries.contains(where: { $0.sets.contains { $0.completedAt == nil } })
        else { return }
        Task {
            await rest.start(duration: entry.restSeconds, exerciseName: entry.exercise?.name ?? "")
            showRest = true
        }
    }
}

private struct SetRow: View {
    let set: SetEntry
    let increment: Double
    var typing: FocusState<Bool>.Binding
    let changeWeight: (Double?) -> Void
    let toggle: () -> Void

    var body: some View {
        let done = set.completedAt != nil
        HStack(spacing: 4) {
            step("minus", "Moins lourd") { changeWeight(set.weight.map { max(0, $0 - increment) }) }
            TextField("kg", value: Binding(get: { set.weight }, set: { changeWeight($0) }),
                      format: .number.locale(Locale(identifier: "fr_FR")))
                .keyboardType(.decimalPad)
                .focused(typing)
                .multilineTextAlignment(.center)
                .font(.title3.bold().monospacedDigit())
                .frame(minWidth: 50, minHeight: 44)
            step("plus", "Plus lourd") { changeWeight((set.weight ?? 0) + increment) }
            Spacer(minLength: 4)
            step("minus", "Une rep de moins") { set.reps = max(0, set.reps - 1) }
            Text("\(set.reps)").font(.title3.bold().monospacedDigit()).frame(minWidth: 30)
            step("plus", "Une rep de plus") { set.reps += 1 }
            Spacer(minLength: 4)
            Button(action: toggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 34))
                    .foregroundStyle(done ? Theme.accent : Theme.secondary)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Série \(set.position + 1) faite" : "Valider la série \(set.position + 1)")
        }
        .opacity(done ? 0.6 : 1)
    }

    private func step(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.secondary)
        .accessibilityLabel(label)
    }
}
