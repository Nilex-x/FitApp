import FitCore
import SwiftUI

struct RestView: View {
    let upNext: String?
    @Environment(\.dismiss) private var dismiss
    @State private var rest = RestController.shared
    @State private var finished = false

    var body: some View {
        TimelineView(.rest(rest.timer)) { timeline in
            let left = rest.timer?.remaining(at: timeline.date) ?? 0
            let duration = rest.timer.map { $0.endDate.timeIntervalSince($0.startDate) } ?? 0
            ViewThatFits(in: .vertical) {
                panel(left: left, duration: duration)
                ScrollView { panel(left: left, duration: duration) }
            }
            .onChange(of: left <= 0 && rest.timer != nil) { _, isOver in finished = isOver }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.warning, trigger: finished) { _, now in now }
        .onChange(of: rest.state == nil) { _, stopped in if stopped { dismiss() } }
    }

    private func panel(left: Double, duration: Double) -> some View {
        VStack(spacing: 24) {
            Text(rest.state?.exerciseName ?? "").font(.title3.bold()).multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Theme.card, lineWidth: 12)
                Circle().trim(from: 0, to: min(1, left / max(duration, 1)))
                    .stroke(Theme.accent.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 4) {
                    Text(left <= 0 ? "Terminé" : rest.timer?.isPaused == true ? "En pause" : "Repos")
                        .font(.headline).foregroundStyle(Theme.secondary)
                    Text(formatDuration(left))
                        .font(.system(size: 76, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(left > 0 ? Theme.text : Theme.alert)
                }.padding(.horizontal, 22)
            }
            .aspectRatio(1, contentMode: .fit).frame(maxWidth: 280)
            if let upNext { Text(upNext).font(.subheadline).multilineTextAlignment(.center) }
            HeartRateBadge()
            HStack(spacing: 12) {
                control("-15 s") { await rest.adjust(by: -15) }
                control(rest.timer?.isPaused == true ? "Reprendre" : "Pause") { await rest.togglePause() }
                control("+15 s") { await rest.adjust(by: 15) }
            }
            PrimaryButton(title: left > 0 ? "Passer" : "Série suivante") {
                Task { await rest.stop() }
                dismiss()
            }
            MiniPlayerView()
        }
        .padding()
    }

    private func control(_ title: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Theme.card, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    /// Un rafraîchissement par seconde affichée, calé sur la fin du repos. En pause, rien ne bouge.
    static func rest(_ timer: RestTimer?) -> PeriodicTimelineSchedule {
        guard let timer, !timer.isPaused else { return .periodic(from: .now, by: 3600) }
        // Juste après chaque seconde pleine, et depuis le passé pour afficher tout de suite.
        return .periodic(from: timer.endDate.addingTimeInterval(0.02 - 3600), by: 1)
    }
}
