import Foundation
import Testing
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
        #expect(rest.completions == 0)
        await rest.clearIfFinished(now: end)
        await rest.clearIfFinished(now: end.addingTimeInterval(1))
        #expect(rest.completions == 1)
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
        #expect(rest.completions == 0)
    }
}
