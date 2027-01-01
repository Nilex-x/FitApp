import FitCore
import SwiftData
import SwiftUI
import UserNotifications

struct TodayView: View {
    let openSession: WorkoutSession?
    let open: (WorkoutSession) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var allTemplates: [WorkoutTemplate]
    @Query(filter: #Predicate<Program> { $0.isActive }) private var programs: [Program]
    private var templates: [WorkoutTemplate] { allTemplates.active }
    /// Dernière séance manquée écartée, au format 20261228.
    @AppStorage("missedDismissed") private var missedDismissed = 0
    /// Dernière semaine de cycle dont l'annonce a été fermée.
    @AppStorage("cycleSeen") private var cycleSeen = ""
    @AppStorage("lastBackup") private var lastBackup = 0.0
    @AppStorage("backupEvery") private var backupEvery = 5
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil },
           sort: \WorkoutSession.startedAt, order: .reverse) private var history: [WorkoutSession]
    @Query private var days: [PlannedDay]
    /// Durée estimée de la séance du jour et sa source.
    @State private var estimate: String?
    // Secondes depuis 1970 ; 0 = jamais.
    @AppStorage("deloadStart") private var deloadStart = 0.0
    @AppStorage("deloadSnooze") private var deloadSnooze = 0.0

    private func date(_ value: Double) -> Date? { value > 0 ? Date(timeIntervalSince1970: value) : nil }
    private var deloadActive: Bool { Deload.isActive(start: date(deloadStart), now: .now) }
    private var deloadDue: Bool {
        Deload.isDue(firstSession: history.last?.startedAt, lastStart: date(deloadStart),
                     snoozedUntil: date(deloadSnooze), now: .now)
    }

    var body: some View {
        let today = Store.template(on: .now, templates, days: days)
        NavigationStack {
            ScrollView {
                // Paresseux : seules les lignes du carnet visibles sont construites.
                LazyVStack(spacing: 14) {
                    if let openSession {
                        WorkoutBanner(title: openSession.name, subtitle: "Séance en cours") {
                            SessionProgress(session: openSession)
                            PrimaryButton(title: "Reprendre") { open(openSession) }
                        }
                        overview
                    } else {
                        backupCard
                        cycleCard
                        missedCard
                        if deloadDue { deloadCard }
                        if deloadActive {
                            Label("Semaine allégée : moins de séries, mêmes charges.", systemImage: "leaf")
                                .foregroundStyle(Theme.alert)
                                .card()
                        }
                        if templates.isEmpty {
                            ContentUnavailableView("Aucun programme", systemImage: "calendar.badge.plus",
                                description: Text("Crée une séance dans l’onglet Programmes."))
                            overview
                        } else {
                            if let today {
                                todayCard(today)
                            } else {
                                Label("Repos aujourd’hui", systemImage: "moon.stars.fill")
                                    .font(.title2.bold()).card()
                            }
                            overview
                            Menu {
                                ForEach(templates) { template in
                                    Button(template.name) { start(template) }.disabled(template.exercises.isEmpty)
                                }
                            } label: {
                                Label("Faire une autre séance", systemImage: "arrow.triangle.swap")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .background(Theme.card, in: .rect(cornerRadius: 14))
                            }
                            if let today, !today.exercises.isEmpty {
                                PlanCard(template: today, deload: deloadActive)
                            }
                        }
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Aujourd'hui")
            .toolbar {
                NavigationLink {
                    BackupView()
                } label: {
                    Label("Sauvegarde", systemImage: "externaldrive")
                }
                NavigationLink {
                    HealthView()
                } label: {
                    Label("Santé et montre", systemImage: "heart.text.square")
                }
                NavigationLink {
                    PadlocksView()
                } label: {
                    Label("Cadenas", systemImage: "lock")
                }
            }
        }
    }

    @ViewBuilder
    private var backupCard: some View {
        let count = history.prefix(30).count { ($0.endedAt?.timeIntervalSince1970 ?? 0) > lastBackup }
        if backupEvery > 0, count >= backupEvery {
            NavigationLink {
                BackupView()
            } label: {
                Label("\(count) séance\(count > 1 ? "s" : "") sans export. Sauvegarder", systemImage: "externaldrive.badge.exclamationmark")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .card()
        }
    }

    /// Le changement de semaine est annoncé une fois, puis rappelé dans la bannière.
    @ViewBuilder
    private var cycleCard: some View {
        if let program = programs.first, let current = program.currentWeek() {
            let monday = Calendar.isoWeek.dateInterval(of: .weekOfYear, for: .now)!.start
            let key = "\(program.uid)-\(Calendar.isoWeek.dayKey(monday))"
            VStack(alignment: .leading, spacing: 8) {
                Text("Cycle · semaine \(current.index + 1) sur \(program.cycle.count)").font(.headline)
                Text(current.week.summary.capitalizedSentence).foregroundStyle(Theme.secondary)
                if cycleSeen != key {
                    Button("Compris") { cycleSeen = key }.frame(minHeight: 44)
                }
            }
            .card()
        }
    }

    /// Une séance manquée se replace à la main, ou pas du tout.
    @ViewBuilder
    private var missedCard: some View {
        if let missed = Store.missedSession(templates, days: days, sessions: Array(history.prefix(30)),
                                            dismissed: missedDismissed) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(missed.template.name) non faite \(missed.date.formatted(.dateTime.weekday(.wide)))")
                    .font(.headline).foregroundStyle(Theme.alert)
                Button("La faire aujourd’hui") {
                    plan(.now, missed.template.name)
                    missedDismissed = missed.day
                }
                .frame(minHeight: 44)
                if let free = Store.nextFreeDay(templates, days: days) {
                    Button("La placer \(free.formatted(.dateTime.weekday(.wide).day().month()))") {
                        plan(free, missed.template.name)
                        missedDismissed = missed.day
                    }
                    .frame(minHeight: 44)
                }
                Button("Laisser tomber") { missedDismissed = missed.day }.frame(minHeight: 44)
            }
            .card()
        }
    }

    private func plan(_ date: Date, _ workout: String) {
        do { try Store.setPlan(Calendar.isoWeek.dayKey(date), workout: workout, in: context) }
        catch { SaveErrors.shared.message = error.localizedDescription }
        context.saveReporting()
    }

    /// La semaine et la dernière séance ; le carnet complet est dans le calendrier.
    @ViewBuilder
    private var overview: some View {
        NavigationLink {
            CalendarView()
        } label: {
            WeekCard(templates: templates, sessions: Array(history.prefix(30)), days: days)
        }
        .buttonStyle(.plain)
        if let last = history.first {
            NavigationLink {
                SessionDetailView(session: last)
            } label: {
                LastSessionCard(session: last)
            }
            .buttonStyle(.plain)
        } else {
            Text("Aucune séance pour l’instant.").foregroundStyle(Theme.secondary).card()
        }
    }

    private func todayCard(_ template: WorkoutTemplate) -> some View {
        let count = template.exercises.count
        return WorkoutBanner(title: template.name,
                             subtitle: "\(count) exercice\(count > 1 ? "s" : "") · \(formatSetCount(template.exercises.reduce(0) { $0 + $1.sets }))") {
            if let estimate { Text(estimate).font(.subheadline) }
            if count > 0 {
                PrimaryButton(title: "Commencer") { start(template) }
            } else {
                Text("Ajoute un exercice dans Programmes pour commencer.")
            }
        }
        .task(id: "\(template.name)-\(history.count)") {
            let (duration, measured) = Store.estimatedDuration(of: template, in: context)
            estimate = duration > 0
                ? "≈ \(formatDurationMinutes(duration)) · " + (measured ? "d’après tes dernières séances" : "d’après le programme")
                : nil
        }
    }

    private var deloadCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Semaine allégée proposée").font(.headline).foregroundStyle(Theme.alert)
            Text("Plus de 5 semaines d'entraînement : ton corps a besoin de souffler. Pendant 7 jours, deux fois moins de séries, mêmes charges.")
            HStack {
                Button("Dans une semaine") {
                    deloadSnooze = Date.now.addingTimeInterval(7 * 86_400).timeIntervalSince1970
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                Button("Alléger cette semaine") { deloadStart = Date.now.timeIntervalSince1970 }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
            }
        }
        .card()
    }

    private func start(_ template: WorkoutTemplate) {
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        open(Store.startSession(from: template, deload: deloadActive, in: context))
    }
}

/// Le programme du jour, avec la charge conseillée avant de commencer.
private struct PlanCard: View {
    let template: WorkoutTemplate
    let deload: Bool
    /// Lus à l'affichage, pas à chaque rafraîchissement de l'écran.
    @State private var advice: [PersistentIdentifier: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Au programme").font(.title3.bold())
            ForEach(Array(template.ordered.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    Text(String(format: "%02d", index + 1))
                        .font(.caption.bold().monospacedDigit()).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exercise?.name ?? "").font(.subheadline.weight(.medium))
                        if !deload, let text = advice[item.id] {
                            Text(text).font(.caption).foregroundStyle(Theme.accent)
                        }
                    }
                    Spacer(minLength: 0)
                    Text("\(item.sets) × \(item.repMin)–\(item.repMax)")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .card()
        .onAppear(perform: load)
        .onChange(of: template.persistentModelID) { load() }
    }

    private func load() {
        var result: [PersistentIdentifier: String] = [:]
        let load = template.program?.currentWeek()?.week.load ?? 0
        for item in template.ordered {
            guard let exercise = item.exercise else { continue }
            let previous = Store.lastPerformance(of: exercise)
            let recommendation = Store.recommendation(
                for: exercise, repMin: item.repMin, repMax: item.repMax, plannedSets: item.sets, performed: previous)
                .adjusted(load: load, step: exercise.increment)
            if recommendation.reason != .noWeight, recommendation.strategy != .manual {
                result[item.id] = recommendation.advice.message
            }
        }
        advice = result
    }
}

private extension String {
    var capitalizedSentence: String { prefix(1).uppercased() + dropFirst() }
}
