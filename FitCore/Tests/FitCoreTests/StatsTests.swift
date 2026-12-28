import Foundation
import Testing
@testable import FitCore

@Suite struct StatsTests {
    let t0 = Date(timeIntervalSince1970: 0)
    let day: TimeInterval = 86_400

    @Test func volumeParMuscle() {
        let totals = Volume.perMuscle([(["Pectoraux", "Triceps"], 3), (["Triceps"], 4), ([], 2), (["Dos"], 0)])
        #expect(totals == ["Pectoraux": 3, "Triceps": 5.5])
    }
    @Test func cibleDe10a20() {
        #expect(Volume.status(9.5) == .below)
        #expect(Volume.status(10) == .inRange)
        #expect(Volume.status(20) == .inRange)
        #expect(Volume.status(20.5) == .above)
    }
    @Test func records() {
        let records = Records(sessions: [
            [PerformedSet(weight: 60, reps: 10), PerformedSet(weight: 60, reps: 9)],
            [PerformedSet(weight: 70, reps: 3)],
        ])
        #expect(records.maxWeight == 70)
        #expect(records.repsAtMaxWeight == 3)
        #expect(records.estimatedMax == 80)
        #expect(records.bestSessionVolume == 1140)
        #expect(records.maxReps == 10)
        #expect(Records(sessions: []).maxWeight == nil)
    }
    @Test func tendanceDuPoids() throws {
        let points = [(date: t0, kg: 70.0), (date: t0 + 7 * day, kg: 70.4), (date: t0 + 14 * day, kg: 70.8)]
        let change = try #require(WeightTrend.weeklyChange(points, now: t0 + 14 * day))
        #expect(abs(change - 0.4) < 0.0001)
    }
    @Test func tendanceInsuffisante() {
        let short = [(date: t0, kg: 70.0), (date: t0 + 5 * day, kg: 71.0), (date: t0 + 10 * day, kg: 72.0)]
        #expect(WeightTrend.weeklyChange(short, now: t0 + 10 * day) == nil)
        let old = [(date: t0, kg: 70.0), (date: t0 + 7 * day, kg: 70.0), (date: t0 + 14 * day, kg: 70.0)]
        #expect(WeightTrend.weeklyChange(old, now: t0 + 60 * day) == nil)
    }
}
