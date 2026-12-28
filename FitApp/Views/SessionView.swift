import FitCore
import SwiftData
import SwiftUI

struct SessionView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var rest = RestController.shared
    @State private var guided = true
    @State private var transitioning = false
    @State private var showRest = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var feedbackEnd: Date?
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
            VStack(spacing: 0) {
                SessionProgress(session: session)
                    .padding(.horizontal).padding(.vertical, 10)
                Picker("Mode de séance", selection: $guided) {
                    Text("Guidé").tag(true)
                    Text("Liste").tag(false)
                }
                .pickerStyle(.segmented).padding(.horizontal)
                if guided, let current = session.nextSet, let entry = current.sessionExercise {
                    ScrollView {
                        HeartRateBadge()
                        let previous = entry.exercise.flatMap { previousByKey[$0.key]?.sets } ?? []
                        GuidedSetView(entry: entry, set: current,
                                      previous: previous.indices.contains(current.position) ? previous[current.position] : nil,
                                      changeWeight: { changeWeight(of: current, in: entry, to: $0) },
                                      complete: { toggle(current, in: entry) }, editing: $typing)
                            .disabled(transitioning || rest.timer != nil)
                        Button("Terminer la séance") {
                            Task { await rest.stop() }
                            showSummary = true
                        }.frame(minHeight: 44)
                    }
                    .id(current.id)
                    .scrollDismissesKeyboard(.interactively)
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            HeartRateBadge().frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(session.ordered) { entry in exerciseCard(entry) }
                            PrimaryButton(title: "Terminer la séance") {
                                Task { await rest.stop() }
                                showSummary = true
                            }
                        }
                        .padding(.vertical).padding(.horizontal, 10)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .screenBackground()
            .navigationTitle(session.isDeload ? "\(session.name) (décharge)" : session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Abandonner", systemImage: "trash", role: .destructive) { confirmAbandon = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if rest.timer != nil {
                        restBar
                    } else if let end = feedbackEnd {
                        Label("Repos terminé", systemImage: "checkmark.circle.fill")
                            .font(.headline).foregroundStyle(Theme.accent)
                            .padding(12).background(Theme.card, in: .capsule)
                            .task(id: end) {
                                let remaining = end.addingTimeInterval(RestController.feedbackWindow).timeIntervalSinceNow
                                do { try await Task.sleep(for: .seconds(max(0, remaining))) } catch { return }
                                if feedbackEnd == end { feedbackEnd = nil }
                            }
                    }
                    if typing {
                        HStack {
                            Spacer()
                            Button("OK") { typing = false }
                                .font(.headline).frame(minWidth: 56, minHeight: 44)
                        }
                        .padding(.horizontal).background(.bar)
                    } else {
                        MiniPlayerView().padding(.horizontal)
                    }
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
        .sheet(isPresented: $showRest) {
            RestView(upNext: session.nextSet.map { set in
                "Ensuite · " + (set.sessionExercise?.exercise?.name ?? "") + " · Série \(set.position + 1)"
            })
        }
        .onAppear { if rest.timer != nil { showRest = true } }
        .task(id: rest.timer) {
            guard let timer = rest.timer, !timer.isPaused else { return }
            do { try await Task.sleep(for: .seconds(timer.remaining(at: .now))) } catch { return }
            if rest.timer == timer { await rest.clearIfFinished() }
        }
        .sheet(item: $replacing) { entry in
            if let exercise = entry.exercise {
                ReplacementView(exercise: exercise) { Store.replace(entry, with: $0, in: context) }
            }
        }
        // La séance reste affichée après la fermeture de la feuille de repos.
        .onChange(of: rest.lastCompletion) { _, end in
            // SwiftUI peut observer une fin bien après le réveil du chrono.
            guard scenePhase == .active, rest.timer == nil, let end,
                  RestController.shouldSignal(end: end, now: .now) else { return }
            feedbackEnd = end
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { feedbackEnd = nil }
        }
        .onChange(of: rest.timer != nil) { _, running in
            if running { feedbackEnd = nil }
        }
        .sensoryFeedback(.warning, trigger: feedbackEnd) { _, end in end != nil }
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
            if !previous.sets.isEmpty {
                let recap = previous.sets.map { set in
                    set.weight.map { "\(formatWeight($0)) kg × \(set.reps)" } ?? "\(set.reps) reps"
                }
                Text("Dernière fois · " + recap.joined(separator: "  /  "))
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 8) {
                Text("Charge (kg)").frame(maxWidth: .infinity)
                Text("Répétitions").frame(width: 118)
                Color.clear.frame(width: 44, height: 1)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.secondary)
            ForEach(entry.ordered) { set in
                SetRow(set: set, increment: entry.exercise?.increment ?? 2.5, typing: $typing,
                       changeWeight: { changeWeight(of: set, in: entry, to: $0) },
                       toggle: { toggle(set, in: entry) })
                if set.completedAt != nil {
                    DisclosureGroup(set.effortDescription.isEmpty ? "Noter la difficulté" : set.effortDescription) {
                        EffortEditor(set: set)
                    }.font(.subheadline)
                }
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
        guard !transitioning else { return }
        typing = false
        if set.completedAt != nil {
            set.completedAt = nil
            set.difficulty = nil
            set.muscleFailure = nil
            context.saveReporting()
            return
        }
        if set.difficulty != nil && set.muscleFailure == nil { set.muscleFailure = false }
        set.completedAt = .now
        guard context.saveReporting() else {
            set.completedAt = nil
            return
        }
        validations += 1
        guard session.nextSet != nil else {
            if guided { guided = false; showSummary = true }
            return
        }
        guard entry.restSeconds > 0, session.needsRest(after: set) else { return }
        transitioning = true
        Task {
            await rest.start(duration: entry.restSeconds, exerciseName: entry.exercise?.name ?? "")
            transitioning = false
            showRest = rest.timer != nil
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
        HStack(spacing: 8) {
            controls {
                step("minus", "Moins lourd") { changeWeight(set.weight.map { max(0, $0 - increment) }) }
                TextField("kg", value: Binding(get: { set.weight }, set: { changeWeight($0) }),
                          format: .number.locale(Locale(identifier: "fr_FR")))
                    .keyboardType(.decimalPad)
                    .focused(typing)
                    .multilineTextAlignment(.center)
                    .font(.headline.monospacedDigit()).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel("Charge en kg, série \(set.position + 1)")
                step("plus", "Plus lourd") { changeWeight((set.weight ?? 0) + increment) }
            }
            controls {
                step("minus", "Une rep de moins") { set.reps = max(0, set.reps - 1) }
                Text("\(set.reps)").font(.headline.monospacedDigit()).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                step("plus", "Une rep de plus") { set.reps += 1 }
            }
            .frame(width: 118)
            Button(action: toggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 34))
                    .foregroundStyle(done ? Theme.accent : Theme.secondary)
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Série \(set.position + 1) faite" : "Valider la série \(set.position + 1)")
        }
    }

    private func controls<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .background(set.completedAt == nil ? Theme.background : Theme.accent.opacity(0.10),
                        in: .rect(cornerRadius: 13))
    }

    private func step(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.subheadline.bold()).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.secondary)
        .accessibilityLabel(label)
    }
}
