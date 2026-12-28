import ActivityKit
import FitCore
import SwiftUI
import WidgetKit

@main
struct FitWidgetsBundle: WidgetBundle {
    var body: some Widget { RestLiveActivity() }
}

struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(title(context)).font(.caption).foregroundStyle(Theme.secondary)
                        Text(context.state.exerciseName).font(.headline).lineLimit(1)
                    }
                    Spacer()
                    Countdown(context: context).font(.largeTitle.bold())
                }
                RestButtons()
            }
            .padding()
            .foregroundStyle(Theme.text)
            .activityBackgroundTint(Theme.background)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(title(context)).font(.headline).padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(context: context).font(.title.bold())
                }
                DynamicIslandExpandedRegion(.bottom) { RestButtons() }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(Theme.accent)
            } compactTrailing: {
                Countdown(context: context).frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(Theme.accent)
            }
        }
    }

    private func title(_ context: ActivityViewContext<RestActivityAttributes>) -> String {
        if context.state.timer.isPaused { return "En pause" }
        return context.isStale ? "Repos terminé" : "Repos"
    }
}

private struct Countdown: View {
    let context: ActivityViewContext<RestActivityAttributes>

    var body: some View {
        Group {
            let timer = context.state.timer
            if timer.isPaused {
                Text(formatDuration(timer.remaining(at: .now)))
            } else if context.isStale {
                Text("0:00")
            } else {
                Text(timerInterval: timer.startDate...max(timer.startDate, timer.endDate), countsDown: true)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .foregroundStyle(Theme.accent)
    }
}

private struct RestButtons: View {
    var body: some View {
        HStack {
            Button(intent: AddRestTimeIntent()) { Text("+15 s").frame(maxWidth: .infinity) }
                .tint(Theme.card)
            Button(intent: SkipRestIntent()) { Text("Passer").frame(maxWidth: .infinity) }
                .tint(Theme.card)
        }
        .foregroundStyle(Theme.text)
        .controlSize(.large)
    }
}
