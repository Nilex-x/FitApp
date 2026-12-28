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
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Séance en cours : \(openSession.name)").font(.headline)
                            PrimaryButton(title: "Reprendre") { open(openSession) }
                        }
                        .card()
                    } else {
                        if deloadDue { deloadCard }
                        if deloadActive {
                            Label("Semaine de décharge : moins de séries, mêmes charges.", systemImage: "leaf")
                                .foregroundStyle(Theme.alert)
                                .card()
                        }
                        if let today { todayCard(today) } else { Text("Repos aujourd'hui.").font(.title2.bold()).card() }
                        Menu {
                            ForEach(templates) { template in
                                Button(template.name) { start(template) }
                            }
                        } label: {
                            Label("Faire une autre séance", systemImage: "arrow.triangle.swap")
                                .frame(minHeight: 44)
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
        VStack(alignment: .leading, spacing: 12) {
            Text(template.name).font(.title.bold())
            ForEach(template.ordered) { item in
                HStack {
                    Text(item.exercise?.name ?? "")
                    Spacer()
                    Text("\(item.sets)×\(item.repMin)-\(item.repMax)").foregroundStyle(Theme.secondary)
                }
            }
            PrimaryButton(title: "Commencer") { start(template) }
        }
        .card()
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
