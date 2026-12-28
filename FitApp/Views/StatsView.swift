import Charts
import FitCore
import SwiftData
import SwiftUI

struct StatsView: View {
    private enum Page: String, CaseIterable {
        case volume = "Volume", exercises = "Records", weight = "Poids"
    }
    @State private var page = Page.volume

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Vue", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                switch page {
                case .volume: VolumeView()
                case .exercises: RecordsView()
                case .weight: WeightView()
                }
            }
            .background(Theme.background)
            .navigationTitle("Progrès")
        }
    }
}

private struct VolumeView: View {
    @State private var weeksAgo = 0

    private var week: DateInterval {
        let calendar = Calendar(identifier: .iso8601)
        let day = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: .now)!
        return calendar.dateInterval(of: .weekOfYear, for: day)!
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack {
                    Button("Semaine précédente", systemImage: "chevron.left") { weeksAgo += 1 }
                        .frame(width: 44, height: 44)
                    Spacer()
                    Text(weeksAgo == 0 ? "Semaine en cours"
                         : "Semaine du \(week.start.formatted(.dateTime.day().month()))")
                        .font(.headline)
                    Spacer()
                    Button("Semaine suivante", systemImage: "chevron.right") { weeksAgo -= 1 }
                        .frame(width: 44, height: 44)
                        .disabled(weeksAgo == 0)
                }
                .labelStyle(.iconOnly)
                Text("Cible : 10 à 20 séries. Muscle secondaire : une demi-série.")
                    .font(.caption).foregroundStyle(Theme.secondary)
                WeekTotals(week: week)
            }
            .padding()
        }
    }
}

private struct WeekTotals: View {
    let week: DateInterval
    @Query private var sessions: [WorkoutSession]

    init(week: DateInterval) {
        self.week = week
        _sessions = Query(filter: Store.sessions(in: week))
    }

    var body: some View {
        let totals = Store.weeklyVolume(sessions, week: week)
        let muscles = Volume.tracked + totals.keys.filter { !Volume.tracked.contains($0) }.sorted()
        if sessions.isEmpty {
            ContentUnavailableView("Aucune séance cette semaine", systemImage: "chart.bar",
                description: Text("Les séries validées apparaîtront ici une fois ta séance enregistrée."))
        } else {
            ForEach(muscles, id: \.self) { muscle in
                row(muscle, totals[muscle] ?? 0, tracked: Volume.tracked.contains(muscle))
            }
        }
    }

    private func row(_ muscle: String, _ sets: Double, tracked: Bool) -> some View {
        let status = Volume.status(sets)
        let color = !tracked || status == .inRange ? Theme.accent : Theme.alert
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(muscle)
                Spacer()
                if tracked, status != .inRange {
                    Text(status == .below ? "sous la cible" : "au-dessus").font(.caption).foregroundStyle(Theme.alert)
                }
                Text(formatWeight(sets)).font(.headline.monospacedDigit())
            }
            ProgressView(value: min(sets, Volume.target.upperBound), total: Volume.target.upperBound)
                .tint(color)
        }
        .card()
    }
}

private struct RecordsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    /// Calculés à l'ouverture, pas à chaque rafraîchissement de l'écran.
    @State private var records: [String: Records]?
    @State private var trends: [String: Trend] = [:]

    var body: some View {
        let done = exercises.compactMap { exercise in records?[exercise.key].map { (exercise, $0) } }
        ScrollView {
            LazyVStack(spacing: 10) {
                if records?.isEmpty == true {
                    ContentUnavailableView("Aucun record", systemImage: "trophy",
                        description: Text("Termine une séance pour voir tes records."))
                }
                ForEach(done, id: \.0.key) { exercise, records in
                    NavigationLink {
                        ExerciseDetailView(exercise: exercise, entry: Catalog.entry(forKey: exercise.key))
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(exercise.name).multilineTextAlignment(.leading)
                                if let trend = trends[exercise.key] { TrendLabel(trend: trend) }
                            }
                            Spacer()
                            Text(records.maxWeight.map { "\(formatWeight($0)) kg" } ?? "\(records.maxReps ?? 0) reps")
                                .font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .onAppear {
            let histories = Store.histories(in: context)
            records = histories.mapValues { Records(sessions: $0.map(\.sets)) }
            trends = histories.compactMapValues(Trend.detect)
        }
    }
}

private struct WeightView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyWeight.date, order: .reverse) private var weights: [BodyWeight]
    @State private var kg: Double?
    @State private var date = Date.now
    @FocusState private var typing: Bool

    private var valid: Bool { kg.map { (30...300).contains($0) } ?? false }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                trendCard
                VStack(spacing: 10) {
                    HStack {
                        TextField("Poids en kg", value: $kg, format: .number.locale(Locale(identifier: "fr_FR")))
                            .keyboardType(.decimalPad)
                            .focused($typing)
                            .font(.title2.bold())
                            .frame(minHeight: 44)
                        DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                            .labelsHidden()
                    }
                    PrimaryButton(title: "Ajouter la pesée") {
                        typing = false
                        // Le champ n'écrit sa valeur qu'en perdant le focus.
                        Task { add() }
                    }
                }
                .card()
                if weights.count >= 2 {
                    Chart(weights) { point in
                        LineMark(x: .value("Date", point.date), y: .value("kg", point.kg))
                        PointMark(x: .value("Date", point.date), y: .value("kg", point.kg))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 180)
                    .card()
                }
                ForEach(weights) { point in
                    HStack {
                        Text(point.date, format: .dateTime.day().month().year())
                        Spacer()
                        Text("\(formatWeight(point.kg)) kg").monospacedDigit()
                        if point.source == "health" {
                            Image(systemName: "heart.fill")
                                .frame(width: 44, height: 44)
                                .foregroundStyle(Theme.secondary)
                                .accessibilityLabel("Importée de Santé")
                        } else {
                            Button("Supprimer la pesée", systemImage: "trash") {
                                context.delete(point)
                                context.saveReporting()
                            }
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 44)
                            .foregroundStyle(Theme.secondary)
                        }
                    }
                    .card()
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .task { await HealthService.importWeights(into: context) }
    }

    private var trendCard: some View {
        let change = WeightTrend.weeklyChange(weights.map { (date: $0.date, kg: $0.kg) }, now: .now)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Tendance sur 3 semaines").font(.headline)
            if let change {
                let inTarget = WeightTrend.target.contains(change)
                Text("\(change >= 0 ? "+" : "")\(formatWeight(change)) kg par semaine")
                    .font(.title.bold()).foregroundStyle(inTarget ? Theme.accent : Theme.alert)
                Text(inTarget ? "Dans l'objectif (+0,25 à +0,5 kg)."
                     : change < WeightTrend.target.lowerBound ? "Sous l'objectif de +0,25 à +0,5 kg."
                     : "Au-dessus de l'objectif de +0,25 à +0,5 kg.")
            } else {
                Text("Il faut au moins 3 pesées réparties sur 14 jours.").foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private func add() {
        guard valid, let kg else { return }
        context.insert(BodyWeight(date: date, kg: kg, source: "manual"))
        context.saveReporting()
        self.kg = nil
        date = .now
    }
}
