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
    @State private var organizing = false
    @State private var editingSettings: Exercise?
    /// Dernière validation annulée, pour pouvoir la rétablir.
    @State private var undone: Undone?
    /// Série qui a lancé le repos en cours.
    @State private var restSet: SetEntry?
    @AppStorage("quickEntry") private var quickEntry = true
    @AppStorage("detailedRIR") private var detailedRIR = false
    @AppStorage("keepAwake") private var keepAwake = false
    @FocusState private var typing: Bool
    /// Dernière performance par clé d'exercice : lue à l'ouverture et au remplacement,
    /// pas à chaque touche.
    @State private var previousByKey: [String: Store.Performance] = [:]

    /// Proposé tant qu'aucune série n'est validée.
    @ViewBuilder private var warmupCard: some View {
        if let warmup = MobilityWarmup.forSession(named: session.name),
           !session.exercises.contains(where: { $0.sets.contains { $0.completedAt != nil } }) {
            WarmupCard(warmup: warmup, startedAt: session.startedAt)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SessionProgress(session: session)
                    .padding(.horizontal).padding(.vertical, 10)
                historyBar
                Picker("Mode de séance", selection: $guided) {
                    Text("Guidé").tag(true)
                    Text("Liste").tag(false)
                }
                .pickerStyle(.segmented).padding(.horizontal)
                if guided, let current = session.nextSet, let entry = current.sessionExercise {
                    ScrollView {
                        HeartRateBadge()
                        warmupCard.padding(.horizontal)
                        let performance = entry.exercise.flatMap { previousByKey[$0.key] } ?? .init()
                        let previous = performance.sets
                        GuidedSetView(entry: entry, set: current, performance: performance,
                                      previous: previous.indices.contains(current.position) ? previous[current.position] : nil,
                                      upNext: upNext(after: current), quick: quickEntry,
                                      changeWeight: { changeWeight(of: current, in: entry, to: $0) },
                                      editing: $typing)
                            .disabled(transitioning || rest.timer != nil)
                        if Store.canPostpone(entry) {
                            Button("Reporter en fin de séance", systemImage: "arrow.down.to.line") {
                                Store.postpone(entry, in: context)
                            }
                            .frame(minHeight: 44)
                            .disabled(transitioning || rest.timer != nil)
                        }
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
                            warmupCard
                            ForEach(session.ordered) { entry in exerciseCard(entry) }
                            Button("Organiser ou ajouter un exercice", systemImage: "arrow.up.arrow.down") {
                                organize()
                            }
                            .frame(minHeight: 44)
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
            .navigationTitle(session.isDeload ? "\(session.name) (allégée)"
                             : session.cycleWeek.map { "\(session.name) · semaine \($0)" } ?? session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Options", systemImage: "ellipsis.circle") {
                        Button("Organiser la séance", systemImage: "arrow.up.arrow.down") { organize() }
                        Toggle("Demander la difficulté", isOn: Binding(get: { !quickEntry }, set: { quickEntry = !$0 }))
                        Toggle("Noter les répétitions en réserve (RIR)", isOn: $detailedRIR)
                        Toggle("Garder l'écran allumé", isOn: $keepAwake)
                    }
                }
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
                    if guided, rest.timer == nil, let current = session.nextSet,
                       let entry = current.sessionExercise {
                        validationBar(current, in: entry)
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
                "Ensuite · " + (set.sessionExercise?.exercise?.name ?? "") + " · \(set.title)"
            })
        }
        .onAppear { if rest.timer != nil { showRest = true } }
        .task(id: rest.timer) {
            guard let timer = rest.timer, !timer.isPaused else { return }
            do { try await Task.sleep(for: .seconds(timer.remaining(at: .now))) } catch { return }
            if rest.timer == timer { await rest.clearIfFinished() }
        }
        .sheet(isPresented: $organizing) {
            OrganizeSessionView(session: session)
        }
        .sheet(item: $editingSettings) { ExerciseSettingsView(exercise: $0) }
        .sheet(item: $replacing) { entry in
            if let exercise = entry.exercise {
                AlternativesView(exercise: exercise) {
                    undone = nil
                    Store.replace(entry, with: $0, in: context)
                }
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
        .onChange(of: keepAwake, initial: true) { UIApplication.shared.isIdleTimerDisabled = keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // Toucher un nombre le sélectionne : la frappe le remplace au lieu de s'y ajouter.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField,
                  [.numberPad, .decimalPad].contains(field.keyboardType) else { return }
            DispatchQueue.main.async { field.selectAll(nil) }
        }
    }

    private var historyBar: some View {
        HStack {
            Label {
                Text(session.startedAt, style: .timer).monospacedDigit()
            } icon: {
                Image(systemName: "stopwatch")
            }
            .font(.subheadline).foregroundStyle(Theme.secondary)
            .accessibilityElement(children: .combine)
            Spacer()
            if let undone, undone.set.modelContext != nil, undone.set.completedAt == nil,
               undone.set.sessionExercise?.exercise === undone.exercise {
                Button("Rétablir", systemImage: "arrow.uturn.forward") { redo(undone) }
                    .frame(minHeight: 44)
            }
            if let last = session.lastCompletedSet {
                Button("Annuler la série", systemImage: "arrow.uturn.backward") { undo(last) }
                    .frame(minHeight: 44)
                    .disabled(transitioning)
            }
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private func validationBar(_ set: SetEntry, in entry: SessionExercise) -> some View {
        Group {
            if quickEntry || set.difficulty != nil {
                PrimaryButton(title: "Série terminée") { toggle(set, in: entry) }
                    .disabled(transitioning)
            } else {
                Label("Choisis la difficulté pour valider la série", systemImage: "hand.tap")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.card, in: .rect(cornerRadius: 16))
            }
        }
        .padding(.horizontal).padding(.top, 8)
        // Fond opaque : le contenu défile dessous sans se mélanger au bouton.
        .background(Theme.background)
    }

    private func organize() {
        // Des séries peuvent y être supprimées : rien à rétablir ensuite.
        undone = nil
        organizing = true
    }

    private func upNext(after current: SetEntry) -> String? {
        let remaining = session.rounds.joined().filter { $0.completedAt == nil && $0 !== current }
        guard let next = remaining.first, let entry = next.sessionExercise else { return "Dernière série de la séance" }
        return "Ensuite · \(entry.exercise?.name ?? "") · \(next.title)"
    }

    private func undo(_ set: SetEntry) {
        guard let date = set.completedAt else { return }
        // Seul le repos lancé par cette série est arrêté. Après réouverture, c'est la dernière validée.
        let ownsRest = restSet.map { $0 === set } ?? (session.lastCompletedSet === set)
        let left = ownsRest ? rest.timer?.remaining(at: .now) : nil
        set.completedAt = nil
        guard context.saveReporting() else {
            set.completedAt = date
            return
        }
        undone = Undone(set: set, exercise: set.sessionExercise?.exercise, date: date, restLeft: left)
        if ownsRest { Task { await rest.stop() } }
    }

    private func redo(_ last: Undone) {
        last.set.completedAt = last.date
        guard context.saveReporting() else {
            last.set.completedAt = nil
            return
        }
        undone = nil
        if let left = last.restLeft, left >= 1, rest.timer == nil {
            startRest(after: last.set, duration: Int(left.rounded(.up)))
        }
    }

    private func startRest(after set: SetEntry, duration: Int) {
        restSet = set
        transitioning = true
        Task {
            await rest.start(duration: duration, exerciseName: set.sessionExercise?.exercise?.name ?? "")
            transitioning = false
            showRest = rest.timer != nil
        }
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
        return VStack(alignment: .leading, spacing: 8) {
            if entry.supersetGroup != nil {
                Text("SUPERSET").font(.caption.bold()).foregroundStyle(Theme.accent)
            }
            HStack {
                Text(entry.exercise?.name ?? "").font(.headline)
                Spacer()
                Menu {
                    Button("Réglages et note", systemImage: "slider.horizontal.3") { editingSettings = entry.exercise }
                    if entry.exercise?.muscles.isEmpty == false, entry.sets.contains(where: { $0.completedAt == nil }) {
                        Button("Alternatives", systemImage: "arrow.triangle.swap") { replacing = entry }
                    }
                    let typed = entry.workSets.filter { $0.completedAt == nil }
                    if !typed.isEmpty {
                        Menu("Type de série", systemImage: "tag") {
                            ForEach(typed) { set in
                                Menu("\(set.title) · \(set.setKind.label)") {
                                    ForEach(SetKind.allCases, id: \.self) { kind in
                                        Button(kind.label) { Store.setKind(kind, of: set, in: context) }
                                    }
                                }
                            }
                        }
                    }
                    Button("Ajouter une série", systemImage: "plus") { Store.addSet(to: entry, in: context) }
                    if Store.canRampUp(entry) {
                        Button("Échauffement 40 · 60 · 80 %", systemImage: "flame.circle") {
                            undone = nil
                            Store.rampUp(entry, in: context)
                        }
                    }
                    Button("Ajouter un échauffement", systemImage: "flame") { Store.addWarmup(to: entry, in: context) }
                    if entry.sets.contains(where: { $0.isWarmup && $0.completedAt == nil }) {
                        Button("Retirer un échauffement", systemImage: "flame.fill") {
                            undone = nil
                            Store.removeWarmup(of: entry, in: context)
                        }
                    }
                    if Store.canRemoveSet(of: entry) {
                        Button("Retirer une série", systemImage: "minus") {
                            undone = nil
                            Store.removeLastSet(of: entry, in: context)
                        }
                    }
                    let movable = entry.ordered.filter { $0.completedAt == nil && Store.previousPending(of: $0) != nil }
                    if !movable.isEmpty {
                        Menu("Changer l’ordre des séries", systemImage: "arrow.up.arrow.down") {
                            ForEach(movable) { set in
                                Button("Avancer : \(set.title.lowercased()) · "
                                       + (set.weight.map { "\(formatWeight($0)) kg × " } ?? "") + "\(set.reps) reps") {
                                    Store.advanceSet(set, in: context)
                                }
                            }
                        }
                    }
                    if Store.canPostpone(entry) {
                        Button("Reporter en fin de séance", systemImage: "arrow.down.to.line") {
                            Store.postpone(entry, in: context)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Modifier \(entry.exercise?.name ?? "l’exercice")")
                if entry.exercise?.muscles.isEmpty == false,
                   entry.sets.contains(where: { $0.completedAt == nil }) {
                    Button("Remplacer (machine prise)", systemImage: "arrow.triangle.2.circlepath") { replacing = entry }
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
            }
            Text("\(entry.repMin)-\(entry.repMax) reps · repos \(formatDuration(Double(entry.restSeconds)))"
                 + (entry.exercise?.equipment == "Haltères" ? " · kg par haltère" : ""))
                .font(.caption).foregroundStyle(Theme.secondary)
            RecommendationCard(entry: entry, previous: previous)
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
            if let settings = entry.exercise?.settingsSummary, !settings.isEmpty {
                Text(settings).font(.caption.weight(.semibold))
            }
            ForEach(entry.ordered) { set in
                if set.isWarmup {
                    Label("Échauffement", systemImage: "flame").font(.caption.bold()).foregroundStyle(Theme.alert)
                }
                if !set.isWarmup, set.setKind != .normal {
                    Label(set.setKind == .isometric ? "Isométrie · secondes" : set.setKind.label, systemImage: "tag")
                        .font(.caption.bold()).foregroundStyle(Theme.accent)
                }
                SetRow(set: set, increment: entry.exercise?.increment ?? 2.5, asksEffort: !quickEntry, typing: $typing,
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
        for other in entry.sets where other.position > set.position && other.completedAt == nil
            && other.weight == old && other.isWarmup == set.isWarmup {
            other.weight = weight
        }
        set.weight = weight
        context.saveReporting()
    }

    private func toggle(_ set: SetEntry, in entry: SessionExercise) {
        guard !transitioning else { return }
        typing = false
        if set.completedAt != nil {
            // Le ressenti est gardé : revalider la série ne demande pas de le ressaisir.
            undo(set)
            return
        }
        undone = nil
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
        // Un repos encore en cours continue : saisir une autre série ne le remet pas à zéro.
        let resting = (rest.timer?.remaining(at: .now) ?? 0) > 0
        guard !resting, entry.restSeconds > 0, session.needsRest(after: set) else { return }
        // Un dropset s'enchaîne ; un rest-pause ne laisse que quelques secondes.
        let next = session.nextSet
        let chained = next?.sessionExercise === entry ? next?.setKind : nil
        guard chained != .dropset else { return }
        startRest(after: set, duration: chained == .restPause ? 15 : entry.restSeconds)
    }
}

private struct Undone {
    let set: SetEntry
    /// Un remplacement réutilise la série : on ne la rétablit pas sous un autre exercice.
    let exercise: Exercise?
    let date: Date
    /// Repos arrêté par l'annulation, à relancer au rétablissement.
    let restLeft: TimeInterval?
}

private struct SetRow: View {
    @Environment(\.modelContext) private var context
    let set: SetEntry
    let increment: Double
    /// Saisie détaillée : la difficulté est demandée avant de valider.
    let asksEffort: Bool
    @State private var choosingEffort = false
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
                    .accessibilityLabel("Charge en kg, \(set.title.lowercased())")
                step("plus", "Plus lourd") { changeWeight((set.weight ?? 0) + increment) }
            }
            controls {
                step("minus", "Une rep de moins") {
                    set.reps = max(0, set.reps - 1)
                    context.saveReporting()
                }
                TextField("0", value: Binding(get: { set.reps }, set: {
                    set.reps = min(10_000, max(0, $0))
                    context.saveReporting()
                }), format: .number)
                    .keyboardType(.numberPad)
                    .focused(typing)
                    .multilineTextAlignment(.center)
                    .font(.headline.monospacedDigit()).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel("Répétitions, \(set.title.lowercased())")
                step("plus", "Une rep de plus") {
                    set.reps += 1
                    context.saveReporting()
                }
            }
            .frame(width: 118)
            Button {
                if asksEffort, !done, set.difficulty == nil {
                    typing.wrappedValue = false
                    choosingEffort = true
                } else {
                    toggle()
                }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 34))
                    .foregroundStyle(done ? Theme.accent : Theme.secondary)
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.isWarmup ? (done ? "Échauffement fait" : "Valider l’échauffement")
                                : (done ? "Série \(set.position + 1) faite" : "Valider la série \(set.position + 1)"))
            .confirmationDialog("Difficulté de la série", isPresented: $choosingEffort, titleVisibility: .visible) {
                ForEach(SetEffort.allCases, id: \.self) { effort in
                    Button(effort.rawValue) {
                        set.difficulty = effort.rawValue
                        toggle()
                    }
                }
            }
        }
        // Au-delà, les deux compteurs ne tiennent plus sur une ligne.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
