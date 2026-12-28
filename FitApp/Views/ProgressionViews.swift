import FitCore
import SwiftData
import SwiftUI

func formatSet(_ set: PerformedSet) -> String {
    (set.weight.map { "\(formatWeight($0)) kg × " } ?? "")
        + "\(set.reps) \(set.kind == .isometric ? "s" : "reps")"
        + (set.kind == .unilateral ? " par côté" : set.kind == .normal || set.kind == .isometric ? "" : " · \(set.kind.label)")
        + (set.rir.map { " · RIR \($0)" } ?? "") + (set.muscleFailure ? " · échec" : "")
}

/// Recommandation de charge pendant la séance : appliquer, modifier ou ignorer.
struct RecommendationCard: View {
    let entry: SessionExercise
    let previous: Store.Performance
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var custom = ""

    var body: some View {
        let recommendation = Store.recommendation(for: entry, performed: previous)
        let pending = entry.workSets.filter { $0.completedAt == nil }
        // Rien à proposer en décharge, sans charge passée ou en progression manuelle.
        if entry.session?.isDeload == false, !entry.adviceDismissed, !pending.isEmpty,
           recommendation.strategy != .manual, let weight = target(recommendation.advice) {
            VStack(alignment: .leading, spacing: 8) {
                Label(recommendation.advice.message,
                      systemImage: isIncrease(recommendation.advice) ? "arrow.up.circle.fill" : "equal.circle.fill")
                    .font(.subheadline.bold()).foregroundStyle(Theme.accent)
                DisclosureGroup("Pourquoi ?") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(recommendation.strategy.label) · \(recommendation.explanation)")
                        if entry.cycleLoad != 0 {
                            Text("Charge ajustée de \(formatWeight(entry.cycleLoad)) % par la semaine de cycle.")
                        }
                        if let date = previous.date {
                            Text("Séance du \(date.formatted(.dateTime.day().month().year())) :")
                        }
                        ForEach(Array(previous.sets.enumerated()), id: \.offset) { _, set in
                            Text(formatSet(set)).monospacedDigit()
                        }
                    }
                    .font(.footnote).foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.footnote)
                HStack {
                    if pending.contains(where: { $0.weight != weight }) {
                        Button("Appliquer") {
                            var reps: Int?
                            if case .increase(_, let target) = recommendation.advice { reps = target }
                            Store.apply(weight: weight, reps: reps, to: entry, in: context)
                        }
                        .buttonStyle(.borderedProminent).foregroundStyle(Theme.background)
                    } else {
                        Label("Appliquée", systemImage: "checkmark").foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Button("Modifier") {
                        custom = formatWeight(pending.first?.weight ?? weight)
                        editing = true
                    }
                    Spacer()
                    Button("Ignorer") {
                        entry.adviceDismissed = true
                        context.saveReporting()
                    }
                }
                .font(.subheadline)
                .frame(minHeight: 44)
                .buttonStyle(.borderless)
            }
            .alert("Charge des séries restantes", isPresented: $editing) {
                TextField("kg", text: $custom).keyboardType(.decimalPad)
                Button("Appliquer") {
                    if let value = Double(custom.replacingOccurrences(of: ",", with: ".")
                        .filter { !$0.isWhitespace }), (0...1000).contains(value) {
                        Store.apply(weight: value, to: entry, in: context)
                    }
                }
                Button("Annuler", role: .cancel) {}
            }
        }
    }

    private func target(_ advice: LoadAdvice) -> Double? {
        switch advice {
        case .increase(let weight, _): weight
        case .keep(let weight): weight
        }
    }

    private func isIncrease(_ advice: LoadAdvice) -> Bool {
        if case .increase = advice { true } else { false }
    }
}

struct TrendLabel: View {
    let trend: Trend

    var body: some View {
        Label(trend.message, systemImage: trend == .stagnation ? "arrow.right" : "arrow.down.right")
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.alert)
    }
}

/// Records avec leur date et leur séance.
struct RecordsCard: View {
    let history: Store.History

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Records").font(.headline)
            ForEach(PersonalRecord.all(in: history), id: \.kind) { record in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(label(record.kind)).foregroundStyle(Theme.secondary)
                        Spacer()
                        Text(record.set.map(formatSet) ?? "\(formatWeight(record.session.volume)) kg")
                            .monospacedDigit()
                    }
                    Text("\(record.session.date.formatted(.dateTime.day().month().year())) · \(record.session.name)"
                         + (record.session.isDeload ? " (décharge)" : ""))
                        .font(.caption).foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .contain)
            }
            if let max = history.compactMap(\.estimatedMax).max() {
                HStack {
                    Text("1RM estimé").foregroundStyle(Theme.secondary)
                    Spacer()
                    Text("\(formatWeight((max * 2).rounded() / 2)) kg").monospacedDigit()
                }
            }
        }
        .card()
    }

    private func label(_ kind: PersonalRecord.Kind) -> String {
        switch kind {
        case .weight: "Charge max"
        case .reps: "Reps max"
        case .volume: "Meilleur volume"
        }
    }
}

/// Deux séances du même exercice, série par série.
struct SessionComparisonView: View {
    let history: Store.History
    @State private var first: Date
    @State private var second: Date

    /// Par défaut : la dernière séance face à la précédente.
    init(history: Store.History) {
        self.history = history
        _first = State(initialValue: history.dropLast().last?.date ?? .distantPast)
        _second = State(initialValue: history.last?.date ?? .distantPast)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading) {
                    picker("Avant", selection: $first)
                    picker("Après", selection: $second)
                }
                .card()
                if let a = history.first(where: { $0.date == first }),
                   let b = history.first(where: { $0.date == second }) {
                    VStack(alignment: .leading, spacing: 8) {
                        total("Volume (kg)", a.volume, b.volume)
                        total("Répétitions", Double(a.totalReps), Double(b.totalReps))
                        total("Séries", Double(a.sets.count), Double(b.sets.count))
                        if let old = a.topWeight, let new = b.topWeight { total("Charge max (kg)", old, new) }
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(0..<max(a.sets.count, b.sets.count), id: \.self) { index in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Série \(index + 1)").font(.subheadline.bold())
                                Text("Avant : " + (a.sets.indices.contains(index) ? formatSet(a.sets[index]) : "—"))
                                Text("Après : " + (b.sets.indices.contains(index) ? formatSet(b.sets[index]) : "—"))
                            }
                            .font(.subheadline).monospacedDigit()
                        }
                    }
                    .card()
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Comparer")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func picker(_ title: String, selection: Binding<Date>) -> some View {
        LabeledContent(title) {
            Picker(title, selection: selection) {
                ForEach(history.reversed(), id: \.date) { item in
                    // L'heure distingue deux séances du même jour.
                    Text(item.date.formatted(.dateTime.day().month().year().hour().minute())
                         + (item.isDeload ? " (décharge)" : ""))
                        .tag(item.date)
                }
            }
            .labelsHidden()
        }
        .frame(minHeight: 44)
    }

    private func total(_ label: String, _ old: Double, _ new: Double) -> some View {
        let delta = new - old
        return HStack {
            Text(label).foregroundStyle(Theme.secondary)
            Spacer()
            Text("\(formatWeight(old)) → \(formatWeight(new))").monospacedDigit()
            Text(delta == 0 ? "=" : (delta > 0 ? "+" : "") + formatWeight(delta))
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(delta < 0 ? Theme.alert : Theme.accent)
        }
        .accessibilityElement(children: .combine)
    }
}
