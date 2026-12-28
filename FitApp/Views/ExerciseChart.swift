import Charts
import FitCore
import SwiftUI

/// Une mesure, une période, l'unité sous le titre. Les trous restent visibles.
struct ExerciseChart: View {
    let history: Store.History
    @State private var metric = ExerciseMetric.weight
    @State private var days = 91

    var body: some View {
        let since = days == 0 ? nil : Calendar.current.date(byAdding: .day, value: -days, to: .now)
        let grouping: ChartPoint.Grouping = days == 0 ? .month : days > 91 ? .week : .session
        let points = ChartPoint.series(history, metric: metric, since: since, grouping: grouping)
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Text(unit(grouping)).font(.caption).foregroundStyle(Theme.secondary)
            Picker("Mesure", selection: $metric) {
                Text("Charge").tag(ExerciseMetric.weight)
                Text("1RM est.").tag(ExerciseMetric.estimatedMax)
                Text("Reps").tag(ExerciseMetric.reps)
                Text("Tonnage").tag(ExerciseMetric.volume)
            }
            .pickerStyle(.segmented)
            Picker("Période", selection: $days) {
                Text("4 sem.").tag(28)
                Text("3 mois").tag(91)
                Text("1 an").tag(365)
                Text("Tout").tag(0)
            }
            .pickerStyle(.segmented)
            if points.count < 2 {
                Text("Encore une séance avec cette mesure pour voir la courbe.").foregroundStyle(Theme.secondary)
            } else {
                Chart(points, id: \.date) { point in
                    LineMark(x: .value("Date", point.date), y: .value(title, point.value),
                             series: .value("Segment", point.segment))
                    PointMark(x: .value("Date", point.date), y: .value(title, point.value))
                        .symbol(point.isDeload ? .diamond : .circle)
                        .foregroundStyle(point.isDeload ? Theme.alert : Theme.accent)
                        .accessibilityLabel(point.date.formatted(.dateTime.day().month().year()))
                        .accessibilityValue(formatWeight(point.value) + (point.isDeload ? ", décharge" : ""))
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 180)
                Text("\(points[0].date.formatted(.dateTime.day().month().year())) – \(points[points.count - 1].date.formatted(.dateTime.day().month().year())) · losange : décharge")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private var title: String {
        switch metric {
        case .weight: "Charge la plus lourde"
        case .estimatedMax: "1RM estimé"
        case .reps: "Répétitions"
        case .volume: "Tonnage"
        }
    }

    private func unit(_ grouping: ChartPoint.Grouping) -> String {
        let unit = metric == .reps ? "répétitions" : "kg"
        return switch grouping {
        case .session: "\(unit) · un point par séance"
        case .week: "\(unit) · un point par semaine"
        case .month: "\(unit) · un point par mois"
        }
    }
}
