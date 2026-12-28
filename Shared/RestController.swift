import ActivityKit
import FitCore
import Foundation
import Observation
import UserNotifications

/// Chrono de repos : état persistant, notification locale et Live Activity.
@MainActor @Observable
final class RestController {
    static let shared = RestController()

    private(set) var state: RestActivityAttributes.ContentState?
    private static let key = "restState"
    private static let notificationID = "rest-end"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key) {
            state = try? JSONDecoder().decode(RestActivityAttributes.ContentState.self, from: data)
        }
    }

    var timer: RestTimer? { state?.timer }

    func start(duration: Int, exerciseName: String) async {
        guard duration > 0 else { return }
        state = .init(timer: RestTimer(duration: Double(duration), now: .now), exerciseName: exerciseName)
        await publish()
    }

    func adjust(by seconds: Double) async {
        guard state != nil else { return }
        state?.timer.adjust(by: seconds, at: .now)
        await publish()
    }

    func togglePause() async {
        guard let timer else { return }
        if timer.isPaused { state?.timer.resume(at: .now) } else { state?.timer.pause(at: .now) }
        await publish()
    }

    func stop() async {
        state = nil
        await publish()
    }

    /// Enlève un chrono terminé, par exemple au retour au premier plan.
    func clearIfFinished() async {
        if let timer, timer.isFinished(at: .now) { await stop() }
    }

    private func publish() async {
        if let state, let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Self.key)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.key)
        }
        scheduleNotification()
        await Self.updateActivity(state)
    }

    private func scheduleNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
        guard let state, !state.timer.isPaused else { return }
        let remaining = state.timer.remaining(at: .now)
        guard remaining >= 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Repos terminé"
        content.body = state.exerciseName
        content.sound = .default
        content.interruptionLevel = .active
        center.add(UNNotificationRequest(
            identifier: Self.notificationID,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false)
        ))
    }

    private nonisolated static func updateActivity(_ state: RestActivityAttributes.ContentState?) async {
        let all = Activity<RestActivityAttributes>.activities
        // Une activité terminée ou balayée reste listée un moment : on ne la réutilise pas.
        let activities = all.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let state else {
            for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        // À la date de fin, iOS marque l'activité « périmée » sans réveiller l'app.
        let content = ActivityContent(
            state: state, staleDate: state.timer.isPaused ? nil : state.timer.endDate
        )
        if activities.isEmpty {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            _ = try? Activity.request(attributes: RestActivityAttributes(), content: content)
        } else {
            for activity in activities { await activity.update(content) }
        }
    }
}
