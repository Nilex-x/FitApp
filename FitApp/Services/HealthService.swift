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

    /// Le même identifiant de synchronisation remplace la séance dans Santé au lieu d'en ajouter une :
    /// on peut réessayer sans créer de doublon.
    static func writeWorkout(id: String, start: Date, end: Date) async throws {
        guard store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else {
            throw HealthSync.Failure.notAuthorized
        }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.addMetadata([HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: 1])
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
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

    private static let anchorKey = "weightAnchor"
    private static let importStartKey = "weightImportStart"

    /// Avance à chaque synchronisation : une réponse arrivée après une plus récente
    /// (ou après une restauration) est ignorée.
    private static var syncGeneration = 0

    /// Après une restauration : la prochaine synchronisation relit tout l'historique Santé suivi.
    static func resetWeightSync() {
        syncGeneration += 1
        UserDefaults.standard.removeObject(forKey: anchorKey)
    }

    /// Reporte dans le carnet les pesées ajoutées ou supprimées dans Santé depuis la dernière fois.
    static func importWeights(into context: ModelContext) async {
        guard isEnabled else { return }
        syncGeneration += 1
        let generation = syncGeneration
        let defaults = UserDefaults.standard
        // Début fixe (90 jours avant la première synchronisation) : l'ancre vaut pour ce filtre.
        if defaults.object(forKey: importStartKey) == nil {
            defaults.set(Date.now.addingTimeInterval(-90 * 86_400), forKey: importStartKey)
        }
        let anchor = defaults.data(forKey: anchorKey).flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0)
        }
        let query = HKAnchoredObjectQueryDescriptor(
            predicates: [.quantitySample(
                type: HKQuantityType(.bodyMass),
                predicate: HKQuery.predicateForSamples(withStart: defaults.object(forKey: importStartKey) as? Date, end: nil)
            )],
            anchor: anchor
        )
        guard let result = try? await query.result(for: store), generation == syncGeneration else { return }
        let saved = merge(
            result.addedSamples.map {
                WeightSample(id: $0.uuid, date: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)))
            },
            deleted: result.deletedObjects.map(\.uuid),
            into: context
        )
        // L'ancre n'avance que si le carnet est à jour.
        if saved, let data = try? NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true) {
            defaults.set(data, forKey: anchorKey)
        }
    }

    struct WeightSample {
        var id: UUID
        var date: Date
        var kg: Double
    }

    @discardableResult
    static func merge(_ samples: [WeightSample], deleted: [UUID] = [], into context: ModelContext) -> Bool {
        // Lecture ratée : on ne touche à rien et l'ancre n'avance pas.
        guard var weights = try? context.fetch(FetchDescriptor<BodyWeight>()) else { return false }
        // Les suppressions d'abord : une correction dans Santé = une suppression et un ajout.
        let removed = Set(deleted)
        for weight in weights where weight.healthUUID.map(removed.contains) == true { context.delete(weight) }
        weights.removeAll { $0.healthUUID.map(removed.contains) == true }

        var known = Set(weights.compactMap(\.healthUUID))
        for sample in samples where !known.contains(sample.id) {
            let near = weights.filter { abs($0.date.timeIntervalSince(sample.date)) < 60 }
            let legacy = near.filter { $0.source == "health" && $0.healthUUID == nil }
            if let old = legacy.first(where: { abs($0.kg - sample.kg) < 0.01 }) ?? legacy.first {
                // Pesée importée par une version précédente : on lui rattache son identifiant.
                // La valeur de Santé fait foi, elle a pu être corrigée depuis.
                old.healthUUID = sample.id
                old.date = sample.date
                old.kg = sample.kg
            } else if near.isEmpty {
                let weight = BodyWeight(date: sample.date, kg: sample.kg, source: "health")
                context.insert(weight)
                weight.healthUUID = sample.id
                weights.append(weight)
            }
            known.insert(sample.id)
        }
        return context.saveReporting()
    }
}
