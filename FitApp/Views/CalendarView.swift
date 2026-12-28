import FitCore
import SwiftData
import SwiftUI

/// Mois d'entraînement, repos datés et carnet du mois.
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var allTemplates: [WorkoutTemplate]
    private var templates: [WorkoutTemplate] { allTemplates.active }
    @Query private var days: [PlannedDay]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil },
           sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var month = Calendar.isoWeek.dateInterval(of: .month, for: .now)!.start
    @State private var selected: Date?

    private let calendar = Calendar.isoWeek

    var body: some View {
        let inMonth = sessions.filter { calendar.isDate($0.startedAt, equalTo: month, toGranularity: .month) }
        ScrollView {
            LazyVStack(spacing: 14) {
                grid(inMonth)
                if let selected { detail(selected) }
                Text("Carnet").font(.title3.bold()).frame(maxWidth: .infinity, alignment: .leading)
                if inMonth.isEmpty {
                    Text("Aucune séance ce mois-ci.").foregroundStyle(Theme.secondary)
                }
                ForEach(inMonth) { session in
                    NavigationLink {
                        SessionDetailView(session: session)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(session.name + (session.isDeload ? " (décharge)" : "")).font(.headline)
                                Text(session.startedAt, format: .dateTime.weekday(.wide).day().month())
                                    .foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            Text(formatSetCount(session.doneSetCount)).foregroundStyle(Theme.secondary)
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Theme.secondary)
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Calendrier")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func grid(_ inMonth: [WorkoutSession]) -> some View {
        let count = calendar.range(of: .day, in: .month, for: month)!.count
        // Lundi en première colonne.
        let blanks = (calendar.component(.weekday, from: month) + 5) % 7
        let today = calendar.startOfDay(for: .now)
        return VStack(spacing: 8) {
            HStack {
                Button("Mois précédent", systemImage: "chevron.left") { move(-1) }.frame(width: 44, height: 44)
                Spacer()
                Text(month, format: .dateTime.month(.wide).year()).font(.headline)
                Spacer()
                Button("Mois suivant", systemImage: "chevron.right") { move(1) }.frame(width: 44, height: 44)
            }
            .labelStyle(.iconOnly)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                ForEach(["L-1", "M-2", "M-3", "J-4", "V-5", "S-6", "D-7"], id: \.self) {
                    Text($0.prefix(1)).font(.caption).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                }
                ForEach((0..<blanks).map { "vide-\($0)" }, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(1...count, id: \.self) { number in
                    let date = calendar.date(byAdding: .day, value: number - 1, to: month)!
                    let status = dayStatus(date, today: today, sessions: inMonth, templates: templates, days: days)
                    let deload = inMonth.contains { $0.isDeload && calendar.isDate($0.startedAt, inSameDayAs: date) }
                    Button { selected = date } label: {
                        VStack(spacing: 2) {
                            Text("\(number)").font(.subheadline.monospacedDigit())
                                .fontWeight(date == today ? .bold : .regular)
                            DayMark(status: status).font(.caption)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected == date ? Theme.accent.opacity(0.18) : .clear, in: .rect(cornerRadius: 8))
                        .overlay {
                            if deload { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.alert) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(date.formatted(.dateTime.day().month(.wide))) : \(status.label)"
                                        + (deload ? ", décharge" : ""))
                }
            }
            // La grille n'a plus de place au-delà.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text("Coche : faite · cercle : prévue · lune : repos · tiret : non faite · cadre : décharge")
                .font(.caption).foregroundStyle(Theme.secondary)
        }
        .card()
    }

    private func detail(_ date: Date) -> some View {
        let key = calendar.dayKey(date)
        let recorded = days.first { $0.day == key }
        let planned = date >= calendar.startOfDay(for: .now)
        let workout = recorded.map(\.workout) ?? (planned ? Store.weeklyTemplate(on: date, templates)?.name : nil)
        return VStack(alignment: .leading, spacing: 8) {
            Text(date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.headline)
            Text(workout.map { "Prévu : \($0)" } ?? (planned || recorded != nil ? "Repos" : "Rien d’enregistré"))
            // Le passé ne se replanifie pas.
            if planned {
                Menu("Changer ce jour", systemImage: "calendar.badge.clock") {
                    Button("Repos", systemImage: "moon") { plan(key, nil) }
                    ForEach(templates) { template in
                        Button(template.name) { plan(key, template.name) }
                    }
                }
                .frame(minHeight: 44)
                if let recorded {
                    Button("Revenir au planning") {
                        context.delete(recorded)
                        context.saveReporting()
                    }
                    .frame(minHeight: 44)
                }
            }
        }
        .card()
    }

    private func plan(_ day: Int, _ workout: String?) {
        do { try Store.setPlan(day, workout: workout, in: context) }
        catch { SaveErrors.shared.message = error.localizedDescription }
        context.saveReporting()
    }

    private func move(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month)!
        selected = nil
    }
}
