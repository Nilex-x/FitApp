import FitCore
import SwiftData
import SwiftUI

func formatDurationMinutes(_ seconds: TimeInterval) -> String {
    "\(max(1, Int((seconds / 60).rounded()))) min"
}

func recordMessage(_ record: NewRecord) -> String {
    switch record {
    case .weight(let weight, let reps): "\(formatWeight(weight)) kg × \(reps)"
    case .reps(let reps, let weight, let previous):
        (weight.map { "\(formatWeight($0)) kg × " } ?? "") + "\(reps) reps (avant : \(previous))"
    }
}

/// Les sept jours de la semaine et les séances faites sur les séances prévues.
struct WeekCard: View {
    let templates: [WorkoutTemplate]
    let sessions: [WorkoutSession]
    let days: [PlannedDay]

    private struct Day: Identifiable {
        let id: Date
        let status: DayStatus
        let planned: Bool
    }

    private var week: [Day] {
        let calendar = Calendar.isoWeek
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)!.start
        let today = calendar.startOfDay(for: .now)
        return (0..<7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: start)!
            let status = dayStatus(date, today: today, sessions: sessions, templates: templates, days: days)
            let recorded = days.first { $0.day == calendar.dayKey(date) }
            let planned = recorded.map { $0.workout != nil }
                ?? (date >= today && Store.weeklyTemplate(on: date, templates) != nil)
            return Day(id: date, status: status, planned: planned)
        }
    }

    var body: some View {
        let week = week
        let start = week[0].id
        let done = sessions.count { $0.startedAt >= start }
        let planned = week.count { $0.planned }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cette semaine").font(.headline)
                Spacer()
                Text("\(done) / \(planned) séances").font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 0) {
                ForEach(week) { day in
                    VStack(spacing: 4) {
                        Text(day.id, format: .dateTime.weekday(.narrow)).font(.caption)
                            .foregroundStyle(Theme.secondary)
                        DayMark(status: day.status)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.id.formatted(.dateTime.weekday(.wide))) : \(day.status.label)")
                }
            }
        }
        .card()
    }
}

/// Chaque état a sa forme, pas seulement sa couleur.
struct DayMark: View {
    let status: DayStatus

    var body: some View {
        Image(systemName: status.symbol)
            .foregroundStyle(status == .done ? Theme.accent : status == .missed ? Theme.alert : Theme.secondary)
            .frame(height: 20)
    }
}

extension DayStatus {
    var symbol: String {
        switch self {
        case .done: "checkmark.circle.fill"
        case .planned: "circle"
        case .rest: "moon.fill"
        case .missed: "minus"
        case .unknown: "circle.dotted"
        }
    }

    var label: String {
        switch self {
        case .done: "faite"
        case .planned: "prévue"
        case .rest: "repos"
        case .missed: "non faite"
        case .unknown: "rien d’enregistré"
        }
    }
}

@MainActor
func dayStatus(_ date: Date, today: Date, sessions: [WorkoutSession], templates: [WorkoutTemplate],
               days: [PlannedDay]) -> DayStatus {
    let calendar = Calendar.isoWeek
    let recorded = days.first { $0.day == calendar.dayKey(date) }
    let planned: Bool? = recorded.map { $0.workout != nil }
        ?? (date >= today ? Store.weeklyTemplate(on: date, templates) != nil : nil)
    return DayStatus.of(done: sessions.contains { calendar.isDate($0.startedAt, inSameDayAs: date) },
                        planned: planned, isPast: date < today)
}

struct LastSessionCard: View {
    let session: WorkoutSession
    /// Calculés à l'affichage.
    @State private var records: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dernière séance · \(session.startedAt.formatted(.dateTime.weekday(.wide).day().month()))")
                .font(.caption).foregroundStyle(Theme.secondary)
            HStack {
                Text(session.name).font(.headline)
                Spacer()
                Text(formatSetCount(session.doneSetCount)
                     + (session.duration.map { " · \(formatDurationMinutes($0))" } ?? ""))
                    .foregroundStyle(Theme.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Theme.secondary)
            }
            ForEach(records, id: \.self) { Label($0, systemImage: "star.fill").font(.subheadline) }
        }
        .card()
        .task(id: session.persistentModelID) {
            records = Store.newRecords(in: session).map { "\($0.exercise.name), \(recordMessage($0.record))" }
        }
    }
}
