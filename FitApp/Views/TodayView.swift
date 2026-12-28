import FitCore
import SwiftData
import SwiftUI
import UserNotifications

struct TodayView: View {
    let openSession: WorkoutSession?
    let open: (WorkoutSession) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var templates: [WorkoutTemplate]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil },
           sort: \WorkoutSession.startedAt, order: .reverse) private var history: [WorkoutSession]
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
        let weekday = Calendar.current.component(.weekday, from: .now)
        let today = templates.first { $0.weekdays.contains(weekday) }
        NavigationStack {
            ScrollView {
                // Paresseux : seules les lignes du carnet visibles sont construites.
                LazyVStack(spacing: 14) {
                    if let openSession {
                        WorkoutBanner(title: openSession.name, subtitle: "Séance en cours") {
                            SessionProgress(session: openSession)
                            PrimaryButton(title: "Reprendre") { open(openSession) }
                        }
                    } else {
                        if deloadDue { deloadCard }
                        if deloadActive {
                            Label("Semaine de décharge : moins de séries, mêmes charges.", systemImage: "leaf")
                                .foregroundStyle(Theme.alert)
                                .card()
                        }
                        if templates.isEmpty {
                            ContentUnavailableView("Aucun programme", systemImage: "calendar.badge.plus",
                                description: Text("Crée une séance dans l’onglet Programmes."))
                        } else {
                            if let today {
                                todayCard(today)
                            } else {
                                Label("Repos aujourd’hui", systemImage: "moon.stars.fill")
                                    .font(.title2.bold()).card()
                            }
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
                    if !history.isEmpty {
                        Text("Carnet").font(.title3.bold()).frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(history) { session in
                            NavigationLink {
                                SessionDetailView(session: session)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(session.name).font(.headline)
                                        Text(session.startedAt, format: .dateTime.weekday(.wide).day().month())
                                            .foregroundStyle(Theme.secondary)
                                    }
                                    Spacer()
                                    Text(formatSetCount(session.ordered.reduce(0) { $0 + $1.done.count }))
                                        .foregroundStyle(Theme.secondary)
                                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Theme.secondary)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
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
            }
        }
    }

    private func todayCard(_ template: WorkoutTemplate) -> some View {
        let count = template.exercises.count
        return WorkoutBanner(title: template.name,
                             subtitle: "\(count) exercice\(count > 1 ? "s" : "") · \(formatSetCount(template.exercises.reduce(0) { $0 + $1.sets }))") {
            if count > 0 {
                PrimaryButton(title: "Commencer") { start(template) }
            } else {
                Text("Ajoute un exercice dans Programmes pour commencer.")
            }
        }
    }

    private var deloadCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Décharge proposée").font(.headline).foregroundStyle(Theme.alert)
            Text("Plus de 5 semaines d'entraînement. Pendant 7 jours : deux fois moins de séries, mêmes charges.")
            HStack {
                Button("Dans une semaine") {
                    deloadSnooze = Date.now.addingTimeInterval(7 * 86_400).timeIntervalSince1970
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                Button("Commencer la décharge") { deloadStart = Date.now.timeIntervalSince1970 }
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
        for item in template.ordered {
            guard let exercise = item.exercise else { continue }
            let previous = Store.lastPerformance(of: exercise)
            let recommendation = Store.recommendation(
                for: exercise, repMin: item.repMin, repMax: item.repMax, plannedSets: item.sets, performed: previous)
            if recommendation.reason != .noWeight, recommendation.strategy != .manual {
                result[item.id] = recommendation.advice.message
            }
        }
        advice = result
    }
}
