import Foundation
import Testing
import UserNotifications
@testable import FitApp

@MainActor @Suite struct RestControllerTests {
    @Test func expirationUniqueSansAnnulerLaNotification() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var notifications: [Bool] = []
        var activities: [Bool] = []
        let rest = RestController(defaults: defaults, notify: { notifications.append($0 != nil) },
                                  activity: { activities.append($0 != nil) })
        await rest.start(duration: 60, exerciseName: "Squat")
        let end = try #require(rest.timer?.endDate)
        await rest.clearIfFinished(now: end.addingTimeInterval(-1))
        #expect(rest.lastCompletion == nil)
        await rest.clearIfFinished(now: end)
        await rest.clearIfFinished(now: end.addingTimeInterval(1))
        #expect(rest.lastCompletion == end)
        #expect(rest.timer == nil)
        #expect(notifications == [true])
        #expect(activities == [true, false])
        let reloaded = RestController(defaults: defaults, notify: { _ in }, activity: { _ in })
        #expect(reloaded.timer == nil)
    }

    @Test func pauseProlongationEtArretSansSignal() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var cancelled = false
        let rest = RestController(defaults: defaults, notify: { cancelled = $0 == nil }, activity: { _ in })
        await rest.start(duration: 60, exerciseName: "Squat")
        let end = try #require(rest.timer?.endDate)
        await rest.adjust(by: 15)
        await rest.clearIfFinished(now: end)
        #expect(rest.timer != nil)
        await rest.togglePause()
        await rest.clearIfFinished(now: .distantFuture)
        #expect(rest.timer?.isPaused == true)
        await rest.stop()
        #expect(cancelled)
        #expect(rest.lastCompletion == nil)
    }

    @Test(arguments: [2.9, 3.0, 300.0])
    func repriseApresExpiration(retard: TimeInterval) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var notifications = 0
        var closures = 0
        let rest = RestController(defaults: defaults, notify: { _ in notifications += 1 },
                                  activity: { if $0 == nil { closures += 1 } })
        await rest.start(duration: 60, exerciseName: "Squat")
        let end = try #require(rest.timer?.endDate)
        await rest.clearIfFinished(now: end.addingTimeInterval(retard))
        #expect(rest.lastCompletion == (retard < 3 ? end : nil))
        #expect(rest.timer == nil)
        #expect(closures == 1)
        #expect(notifications == 1)
        #expect(!RestController.shouldSignal(end: end, now: end.addingTimeInterval(300)))
    }

    @Test func reductionAZeroDeclencheUneSeuleFin() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var requests: [UNNotificationRequest?] = []
        var closures = 0
        let rest = RestController(defaults: defaults, notify: {
            requests.append(RestController.notificationRequest(for: $0))
        }, activity: { if $0 == nil { closures += 1 } })
        await rest.start(duration: 10, exerciseName: "Squat")
        await rest.adjust(by: -15)
        let end = try #require(rest.timer?.endDate)
        await rest.clearIfFinished(now: end)
        await rest.clearIfFinished(now: end.addingTimeInterval(1))
        try #require(requests.count == 2)
        #expect(requests[0]?.trigger is UNTimeIntervalNotificationTrigger)
        let immediate = try #require(requests[1])
        #expect(immediate.trigger == nil)
        #expect(immediate.content.sound != nil)
        #expect(rest.lastCompletion == end)
        #expect(closures == 1)
    }
}
