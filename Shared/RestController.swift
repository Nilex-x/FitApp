import ActivityKit
import FitCore
import Foundation
import Observation
import UserNotifications

/// Chrono de repos : état persistant, notification locale et Live Activity.
@MainActor @Observable
final class RestController {
    static let shared = RestController(defaults: .standard, notify: scheduleNotification, activity: updateActivity)

    private(set) var lastCompletion: Date?
    static let feedbackWindow: TimeInterval = 3

    static func shouldSignal(end: Date, now: Date) -> Bool {
        (0..<feedbackWindow).contains(now.timeIntervalSince(end))
    }

    private let defaults: UserDefaults
    private let notify: @MainActor (RestActivityAttributes.ContentState?) -> Void
    private let activity: @MainActor (RestActivityAttributes.ContentState?) async -> Void

    private(set) var state: RestActivityAttributes.ContentState?
    private static let key = "restState"
    private static let notificationID = "rest-end"

    init(defaults: UserDefaults,
         notify: @escaping @MainActor (RestActivityAttributes.ContentState?) -> Void,
         activity: @escaping @MainActor (RestActivityAttributes.ContentState?) async -> Void) {
        self.defaults = defaults
        self.notify = notify
        self.activity = activity
        if let data = defaults.data(forKey: Self.key) {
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

    /// À échéance, iOS peut encore être en train de livrer la notification.
    /// Seul un arrêt volontaire doit l'annuler. Consommer l'état avant le premier await
    /// évite un double signal si le réveil de l'app coïncide avec celui du chrono.
    func clearIfFinished(now: Date = .now) async {
        guard let timer, timer.isFinished(at: now) else { return }
        state = nil
        defaults.removeObject(forKey: Self.key)
        // Même après une longue suspension, libérer la série suivante sans rejouer l’alerte.
        if Self.shouldSignal(end: timer.endDate, now: now) {
            lastCompletion = timer.endDate
        }
        await activity(nil)
    }

    private func publish() async {
        if let state, let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
        notify(state)
        await activity(state)
    }

    private static func scheduleNotification(_ state: RestActivityAttributes.ContentState?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
        if let request = notificationRequest(for: state) { center.add(request) }
    }

    static func notificationRequest(for state: RestActivityAttributes.ContentState?,
                                    now: Date = .now) -> UNNotificationRequest? {
        guard let state, !state.timer.isPaused else { return nil }
        let remaining = state.timer.remaining(at: now)
        // Une réduction à zéro doit aussi déclencher le signal de fin.
        let content = UNMutableNotificationContent()
        content.title = "Repos terminé"
        content.body = state.exerciseName
        content.sound = .default
        content.interruptionLevel = .active
        return UNNotificationRequest(
            identifier: Self.notificationID,
            content: content,
            trigger: remaining > 0 ? UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false) : nil
        )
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
