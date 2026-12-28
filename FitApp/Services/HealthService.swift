import FitCore
import Foundation
import HealthKit
import SwiftData

/// Apple Santé : lit cœur, sommeil et poids ; écrit les séances de musculation.
/// iOS ne dit jamais si la lecture a été refusée : un refus ressemble à « aucune donnée ».
@MainActor
enum HealthService {
    private static let store = HKHealthStore()
    private static let enabledKey = "healthEnabled"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static func connect() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(
            toShare: [HKObjectType.workoutType()],
            read: [HKQuantityType(.bodyMass), HKQuantityType(.heartRate), HKCategoryType(.sleepAnalysis)]
        )
        UserDefaults.standard.set(true, forKey: enabledKey)
    }

    static func saveWorkout(start: Date, end: Date) async {
        guard isEnabled, end > start,
              store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
        } catch {
            // La séance reste dans le carnet ; seule la copie dans Santé manque.
            print("Séance non écrite dans Santé : \(error)")
        }
    }

    static func latestHeartRate() async -> (bpm: Int, date: Date)? {
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1
        )
        guard let sample = try? await query.result(for: store).first else { return nil }
        let unit = HKUnit.count().unitDivided(by: .minute())
        return (Int(sample.quantity.doubleValue(for: unit).rounded()), sample.endDate)
    }

    /// Sommeil entre hier 18 h et aujourd'hui midi.
    static func lastNightSleep(now: Date = .now) async -> TimeInterval? {
        let today = Calendar.current.startOfDay(for: now)
        let window = DateInterval(start: today.addingTimeInterval(-6 * 3600), end: today.addingTimeInterval(12 * 3600))
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: HKQuery.predicateForSamples(withStart: window.start, end: window.end)
            )],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
        let samples = (try? await query.result(for: store)) ?? []
        let duration = Sleep.duration(
            samples.filter { asleep.contains($0.value) }
                .compactMap { DateInterval(start: $0.startDate, end: $0.endDate).intersection(with: window) }
        )
        return duration > 0 ? duration : nil
    }

    /// Ajoute au carnet de poids les pesées des 90 derniers jours encore absentes.
    static func importWeights(into context: ModelContext) async {
        guard isEnabled else { return }
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(
                type: HKQuantityType(.bodyMass),
                predicate: HKQuery.predicateForSamples(withStart: .now.addingTimeInterval(-90 * 86_400), end: nil)
            )],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await query.result(for: store) else { return }
        merge(samples.map { (date: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo))) },
              into: context)
    }

    static func merge(_ samples: [(date: Date, kg: Double)], into context: ModelContext) {
        var known = ((try? context.fetch(FetchDescriptor<BodyWeight>())) ?? []).map(\.date)
        for sample in samples where !known.contains(where: { abs($0.timeIntervalSince(sample.date)) < 60 }) {
            context.insert(BodyWeight(date: sample.date, kg: sample.kg, source: "health"))
            known.append(sample.date)
        }
        context.saveReporting()
    }
}
