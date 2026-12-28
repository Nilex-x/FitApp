import FitCore
import SwiftUI

struct RestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rest = RestController.shared
    @State private var finished = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let left = rest.timer?.remaining(at: timeline.date) ?? 0
            VStack(spacing: 24) {
                Text(rest.state?.exerciseName ?? "").font(.headline).foregroundStyle(Theme.secondary)
                Text(left > 0 ? formatDuration(left) : "0:00")
                    .font(.system(size: 88, weight: .bold).monospacedDigit())
                    .foregroundStyle(left > 0 ? Theme.accent : Theme.alert)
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
            .onChange(of: left <= 0 && rest.timer != nil) { _, isOver in finished = isOver }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.warning, trigger: finished) { _, now in now }
        .onChange(of: rest.state == nil) { _, stopped in if stopped { dismiss() } }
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
