import FitCore
import SwiftData
import SwiftUI

/// Deux séances similaires : totaux, puis détail par exercice.
struct WorkoutComparisonView: View {
    let session: WorkoutSession
    let candidates: [WorkoutSession]
    @State private var reference: PersistentIdentifier?

    var body: some View {
        let other = candidates.first { $0.persistentModelID == reference } ?? candidates.first
        ScrollView {
            VStack(spacing: 14) {
                Picker("Comparer avec", selection: $reference) {
                    ForEach(candidates) { item in
                        Text("\(item.name) · \(item.startedAt.formatted(.dateTime.day().month().year()))")
                            .tag(Optional(item.persistentModelID))
                    }
                }
                .card()
                if let other { comparison(other, session) }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Comparaison")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reference = reference ?? candidates.first?.persistentModelID }
    }

    @ViewBuilder
    private func comparison(_ old: WorkoutSession, _ new: WorkoutSession) -> some View {
        let a = sets(old), b = sets(new)
        let deload = old.isDeload || new.isDeload
        if deload {
            Label("Une des deux séances est une décharge.", systemImage: "leaf")
                .foregroundStyle(Theme.alert).card()
        }
        VStack(spacing: 8) {
            row("", old.startedAt.formatted(.dateTime.day().month()), new.startedAt.formatted(.dateTime.day().month()), "écart")
                .font(.caption).foregroundStyle(Theme.secondary)
            total("Durée (min)", (old.duration ?? 0) / 60, (new.duration ?? 0) / 60)
            total("Séries", Double(old.doneSetCount), Double(new.doneSetCount))
            total("Répétitions", Double(a.values.joined().reduce(0) { $0 + $1.reps }),
                  Double(b.values.joined().reduce(0) { $0 + $1.reps }))
            total("Tonnage (kg)", tonnage(a), tonnage(b))
            total("Records", Double(Store.newRecords(in: old).count), Double(Store.newRecords(in: new).count))
            if Set(a.keys) != Set(b.keys) {
                Text("Les listes d’exercices diffèrent : les totaux portent sur chaque séance entière.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        .card()
        Text("Tonnage = charge saisie × reps (haltères : par haltère). Séries sans charge exclues.")
            .font(.caption).foregroundStyle(Theme.secondary)
        ForEach(names(new) + names(old).filter { b[$0.key] == nil }, id: \.key) { exercise in
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.name).font(.headline)
                Text("Avant : " + text(a[exercise.key]))
                Text("Après : " + text(b[exercise.key]))
            }
            .font(.subheadline).monospacedDigit()
            .card()
        }
    }

    private func sets(_ session: WorkoutSession) -> [String: [PerformedSet]] {
        session.ordered.reduce(into: [:]) { result, entry in
            if let key = entry.exercise?.key, !entry.done.isEmpty { result[key, default: []] += entry.done }
        }
    }

    private func names(_ session: WorkoutSession) -> [(key: String, name: String)] {
        var seen = Set<String>()
        return session.ordered.compactMap { entry in
            guard let exercise = entry.exercise, !entry.done.isEmpty, seen.insert(exercise.key).inserted else { return nil }
            return (exercise.key, exercise.name)
        }
    }

    private func tonnage(_ sets: [String: [PerformedSet]]) -> Double {
        sets.values.joined().reduce(0) { $0 + ($1.weight ?? 0) * Double($1.reps) }
    }

    private func text(_ sets: [PerformedSet]?) -> String {
        sets?.map(formatSet).joined(separator: "  /  ") ?? "non fait ce jour-là"
    }

    /// Écarts signés, sans couleur : une baisse n'est pas une faute.
    private func total(_ label: String, _ old: Double, _ new: Double) -> some View {
        let delta = new.rounded() - old.rounded()
        return row(label, formatWeight(old.rounded()), formatWeight(new.rounded()),
                   delta == 0 ? "=" : (delta > 0 ? "+" : "") + formatWeight(delta))
    }

    private func row(_ label: String, _ old: String, _ new: String, _ delta: String) -> some View {
        HStack {
            Text(label).frame(maxWidth: .infinity, alignment: .leading)
            Text(old).frame(width: 66, alignment: .trailing)
            Text(new).frame(width: 66, alignment: .trailing)
            Text(delta).bold().frame(width: 58, alignment: .trailing)
        }
        .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
