import Charts
import FitCore
import SwiftData
import SwiftUI

extension Goal.Level {
    var label: String {
        switch self {
        case .none: "aucune"
        case .underHalf: "moins de la moitié"
        case .overHalf: "plus de la moitié"
        case .reached: "atteint"
        case .above: "au-dessus"
        }
    }

    var color: Color {
        switch self {
        case .none: Color(hex: 0x2C2F35)
        case .underHalf: Theme.accent.opacity(0.25)
        case .overHalf: Theme.accent.opacity(0.55)
        case .reached: Theme.accent
        case .above: Theme.alert
        }
    }
}

/// Silhouette schématique avant et arrière. La liste dessous donne les mêmes valeurs.
struct MuscleMap: View {
    let color: (String) -> Color

    /// Muscle (vide : hors carte), x, y, largeur, hauteur, sur une grille de 100 × 200.
    /// Chaque forme du côté gauche est reflétée à droite.
    private static let front: [(String, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        ("", 41, 2, 18, 22), ("Cou", 44, 24, 12, 8), ("Trapèzes", 33, 29, 12, 7), ("Épaules", 21, 33, 15, 18),
        ("Pectoraux", 34, 37, 16, 20), ("Biceps", 17, 52, 12, 26), ("Avant-bras", 11, 80, 11, 30),
        ("Abdominaux", 39, 59, 11, 38), ("Abducteurs", 30, 90, 9, 16), ("Quadriceps", 31, 104, 14, 46),
        ("Adducteurs", 44, 102, 6, 30), ("Mollets", 32, 156, 11, 36),
    ]
    private static let back: [(String, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        ("", 41, 2, 18, 22), ("Cou", 44, 24, 12, 8), ("Trapèzes", 36, 30, 14, 24), ("Épaules", 21, 33, 15, 18),
        ("Dos", 33, 54, 17, 27), ("Triceps", 17, 52, 12, 26), ("Avant-bras", 11, 80, 11, 30),
        ("Lombaires", 41, 81, 9, 16), ("Fessiers", 33, 97, 17, 20), ("Ischio-jambiers", 32, 119, 16, 34),
        ("Mollets", 32, 156, 13, 36),
    ]

    var body: some View {
        HStack(spacing: 20) {
            silhouette(Self.front, "Avant")
            silhouette(Self.back, "Arrière")
        }
        .frame(height: 250)
        .accessibilityHidden(true)
    }

    private func silhouette(_ parts: [(String, CGFloat, CGFloat, CGFloat, CGFloat)], _ title: String) -> some View {
        VStack {
            Canvas { context, size in
                let scale = min(size.width / 100, size.height / 200)
                let offset = (size.width - 100 * scale) / 2
                for (muscle, x, y, width, height) in parts {
                    for left in Set([x, 100 - x - width]) {
                        let rect = CGRect(x: offset + left * scale, y: y * scale, width: width * scale, height: height * scale)
                        context.fill(Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2),
                                     with: .color(muscle.isEmpty ? Goal.Level.none.color : color(muscle)))
                    }
                }
            }
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}

struct VolumeView: View {
    private enum Period: Int, CaseIterable {
        case week = 1, month = 4, quarter = 13, year = 52
        var label: String {
            switch self {
            case .week: "Semaine"
            case .month: "4 sem."
            case .quarter: "3 mois"
            case .year: "1 an"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @State private var period = Period.week
    @State private var weeksAgo = 0
    @State private var editingGoals = false
    @State private var weeks: [WeekVolume] = []
    @State private var goals: [String: Goal] = [:]

    private var shownDate: Date { Calendar.isoWeek.date(byAdding: .weekOfYear, value: -weeksAgo, to: .now)! }

    var body: some View {
        // Une semaine : ses totaux. Plusieurs : la moyenne des semaines complètes.
        let average = WeekVolume.average(weeks)
        let totals = period == .week ? weeks.last?.muscles ?? [:] : average.muscles
        let empty = period == .week ? weeks.last?.hasSession != true : average.count == 0
        let muscles = Volume.tracked + Set(goals.keys).union(totals.keys).subtracting(Volume.tracked).sorted()
        ScrollView {
            VStack(spacing: 10) {
                Picker("Période", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.label) }
                }
                .pickerStyle(.segmented)
                if period == .week { weekSelector }
                Text(caption(average.count)).font(.caption).foregroundStyle(Theme.secondary)
                Button("Objectifs", systemImage: "target") { editingGoals = true }.frame(minHeight: 44)
                if empty {
                    ContentUnavailableView(
                        period == .week ? "Aucune séance cette semaine" : "Aucune semaine complète",
                        systemImage: "chart.bar",
                        description: Text("Les séries validées apparaîtront ici une fois ta séance enregistrée."))
                } else {
                    VStack(spacing: 8) {
                        MuscleMap { muscle in
                            goals[muscle]?.level(totals[muscle] ?? 0).color
                                ?? (totals[muscle] == nil ? Goal.Level.none.color : Theme.secondary)
                        }
                        legend
                    }
                    .card()
                    ForEach(muscles, id: \.self) { muscle in
                        NavigationLink {
                            MuscleChartView(muscle: muscle, goal: goals[muscle])
                        } label: {
                            row(muscle, totals[muscle] ?? 0)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding()
        }
        .onAppear(perform: load)
        .onChange(of: period) { weeksAgo = 0; load() }
        .onChange(of: weeksAgo) { load() }
        .sheet(isPresented: $editingGoals, onDismiss: load) { GoalsView() }
    }

    private func load() {
        weeks = Store.weekVolumes(period.rawValue, now: shownDate, in: context)
        // La semaine affichée est passée : elle n'est plus « en cours ».
        goals = Store.goals(in: context)
    }

    private func caption(_ count: Int) -> String {
        let rule = "Muscle principal 1, secondaire ½."
        if period == .week {
            let running = weeksAgo == 0 ? " Semaine en cours : rien n’est jugé avant dimanche." : ""
            let deload = weeks.last?.isDeload == true ? " Semaine de décharge." : ""
            return rule + running + deload
        }
        return "Moyenne de \(count) semaine\(count > 1 ? "s" : "") complète\(count > 1 ? "s" : ""), sans la semaine en cours, les décharges ni les semaines sans séance. " + rule
    }

    private var weekSelector: some View {
        let start = Calendar.isoWeek.dateInterval(of: .weekOfYear, for: shownDate)!.start
        return HStack {
            Button("Semaine précédente", systemImage: "chevron.left") { weeksAgo += 1 }.frame(width: 44, height: 44)
            Spacer()
            Text(weeksAgo == 0 ? "Semaine en cours" : "Semaine du \(start.formatted(.dateTime.day().month()))")
                .font(.headline)
            Spacer()
            Button("Semaine suivante", systemImage: "chevron.right") { weeksAgo -= 1 }.frame(width: 44, height: 44)
                .disabled(weeksAgo == 0)
        }
        .labelStyle(.iconOnly)
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading) {
            ForEach([Goal.Level.none, .underHalf, .overHalf, .reached, .above], id: \.self) { level in
                HStack(spacing: 6) {
                    Circle().fill(level.color).frame(width: 10, height: 10)
                    Text(level.label).font(.caption)
                }
            }
        }
    }

    private func row(_ muscle: String, _ sets: Double) -> some View {
        let goal = goals[muscle]
        let level = goal?.level(sets)
        // La semaine en cours n'est jamais jugée « sous l'objectif ».
        let running = period == .week && weeksAgo == 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(muscle)
                Spacer()
                if let goal, let level, !running, level != .reached {
                    Text(level == .above ? "au-dessus" : "sous l’objectif").font(.caption).foregroundStyle(Theme.alert)
                }
                Text(formatWeight((sets * 10).rounded() / 10)).font(.headline.monospacedDigit())
                if let goal {
                    Text("/ \(formatWeight(goal.minimum))–\(formatWeight(goal.maximum))")
                        .font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            if let goal {
                ProgressView(value: min(sets, goal.maximum), total: goal.maximum)
                    .tint(level == .above ? Theme.alert : Theme.accent)
            }
        }
        .card()
    }
}

/// Séries par semaine d'un muscle.
struct MuscleChartView: View {
    let muscle: String
    let goal: Goal?
    @Environment(\.modelContext) private var context
    @State private var count = 8
    @State private var weeks: [WeekVolume] = []

    var body: some View {
        let average = WeekVolume.average(weeks)
        ScrollView {
            VStack(spacing: 14) {
                Picker("Période", selection: $count) {
                    Text("8 sem.").tag(8)
                    Text("6 mois").tag(26)
                    Text("1 an").tag(52)
                    Text("Tout").tag(520)
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Séries par semaine · secondaires comptés ½").font(.headline)
                    Chart {
                        if let goal {
                            RectangleMark(yStart: .value("Minimum", goal.minimum), yEnd: .value("Maximum", goal.maximum))
                                .foregroundStyle(Theme.accent.opacity(0.12))
                        }
                        ForEach(weeks, id: \.start) { week in
                            if week.hasSession {
                                BarMark(x: .value("Semaine", week.start, unit: .weekOfYear),
                                        y: .value("Séries", week.muscles[muscle] ?? 0))
                                    .foregroundStyle(week.isDeload ? Theme.alert : Theme.accent)
                                    .opacity(week.isIncomplete ? 0.4 : 1)
                                    .annotation { if week.isDeload { Text("D").font(.caption2) } }
                            }
                        }
                    }
                    .frame(height: 200)
                    Text("Bande : objectif. D : décharge. Barre pâle : semaine incomplète. Aucune barre : aucune séance.")
                        .font(.caption).foregroundStyle(Theme.secondary)
                    Text(average.count == 0 ? "Pas encore de semaine complète."
                         : "Moyenne : \(formatWeight(((average.muscles[muscle] ?? 0) * 10).rounded() / 10)) séries sur \(average.count) semaines complètes")
                }
                .card()
                VStack(alignment: .leading, spacing: 6) {
                    Text("En tableau").font(.headline)
                    ForEach(weeks.reversed().prefix(26), id: \.start) { week in
                        HStack {
                            Text("Sem. du \(week.start.formatted(.dateTime.day().month()))"
                                 + (week.isDeload ? " (décharge)" : ""))
                            Spacer()
                            Text(week.hasSession ? formatWeight(week.muscles[muscle] ?? 0) : "—").monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                .card()
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(muscle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onChange(of: count) { load() }
    }

    private func load() { weeks = Store.weekVolumes(count, in: context) }
}

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutTemplate.position) private var allTemplates: [WorkoutTemplate]
    private var templates: [WorkoutTemplate] { allTemplates.active }
    @State private var goals: [String: Goal] = [:]

    var body: some View {
        // Séries que le planning actuel donne chaque semaine.
        let planned = Volume.perMuscle(templates.flatMap { template in
            template.exercises.map { (muscles: $0.exercise?.muscles ?? [], sets: $0.sets * template.weekdays.count) }
        })
        NavigationStack {
            Form {
                Section {
                    ForEach(Catalog.allMuscles, id: \.self) { muscle in
                        VStack(alignment: .leading) {
                            Toggle(muscle, isOn: Binding(get: { goals[muscle] != nil }, set: {
                                save(muscle, $0 ? .standard : Goal(minimum: 0, maximum: 0))
                            }))
                            Text("Prévu au programme : \(formatWeight(planned[muscle] ?? 0))")
                                .font(.caption).foregroundStyle(Theme.secondary)
                            if let goal = goals[muscle] {
                                Stepper("Minimum : \(Int(goal.minimum))", value: Binding(get: { goal.minimum }, set: {
                                    save(muscle, Goal(minimum: $0, maximum: max($0, goal.maximum)))
                                }), in: 1...100)
                                Stepper("Maximum : \(Int(goal.maximum))", value: Binding(get: { goal.maximum }, set: {
                                    save(muscle, Goal(minimum: min($0, goal.minimum), maximum: $0))
                                }), in: 1...100)
                            }
                        }
                    }
                } footer: {
                    Text("En séries par semaine. L’objectif actuel juge aussi les semaines passées.")
                }
                .listRowBackground(Theme.card)
                Button("Revenir aux objectifs de départ") {
                    Store.resetGoals(in: context)
                    goals = Store.goals(in: context)
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Objectifs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("OK") { dismiss() } }
        }
        .onAppear { goals = Store.goals(in: context) }
    }

    private func save(_ muscle: String, _ goal: Goal) {
        do { try Store.setGoal(muscle, goal, in: context) }
        catch { SaveErrors.shared.message = error.localizedDescription }
        context.saveReporting()
        goals = Store.goals(in: context)
    }
}
