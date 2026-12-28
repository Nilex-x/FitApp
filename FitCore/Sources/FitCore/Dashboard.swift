import Foundation

public extension Calendar {
    /// Semaines ISO, du lundi au dimanche, dans le fuseau de l'appareil.
    static var isoWeek: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }

    /// Un jour sous la forme 20261228 : indépendant du fuseau où il est relu.
    func dayKey(_ date: Date) -> Int {
        let parts = dateComponents([.year, .month, .day], from: date)
        return parts.year! * 10_000 + parts.month! * 100 + parts.day!
    }
}

public enum SessionDuration {
    /// Au-delà, la séance a sans doute été laissée ouverte.
    public static let longest: TimeInterval = 4 * 3600
    public static let secondsPerSet = 40.0

    /// Médiane des 5 dernières durées plausibles. `durations` va de la plus récente à la plus ancienne.
    /// Nil sous 3 séances.
    public static func median(_ durations: [TimeInterval]) -> TimeInterval? {
        let recent = durations.filter { $0 > 0 && $0 <= longest }.prefix(5).sorted()
        guard recent.count >= 3 else { return nil }
        let middle = recent.count / 2
        return recent.count % 2 == 1 ? recent[middle] : (recent[middle - 1] + recent[middle]) / 2
    }

    /// D'après le programme : environ 40 s par série, plus le repos prévu.
    public static func fromPlan(_ items: [(sets: Int, rest: Int)]) -> TimeInterval {
        items.reduce(0) { $0 + Double($1.sets) * (secondsPerSet + Double($1.rest)) }
    }
}

public enum DayStatus: Equatable, Sendable {
    case done, planned, rest, missed
    /// Passé jamais enregistré : rien à en dire.
    case unknown

    /// `planned` : nil si rien n'est connu pour ce jour, false pour un repos.
    public static func of(done: Bool, planned: Bool?, isPast: Bool) -> DayStatus {
        if done { return .done }
        guard let planned else { return .unknown }
        if !planned { return .rest }
        return isPast ? .missed : .planned
    }
}

/// Le volume musculaire d'une semaine.
public struct WeekVolume: Equatable, Sendable {
    public var start: Date
    public var muscles: [String: Double]
    public var hasSession: Bool
    public var isDeload: Bool
    /// Semaine en cours, ou première de l'historique.
    public var isIncomplete: Bool

    public var counts: Bool { hasSession && !isDeload && !isIncomplete }

    public struct Session: Sendable {
        public var date: Date
        public var isDeload: Bool
        public var entries: [(muscles: [String], sets: Int)]
        public init(date: Date, isDeload: Bool, entries: [(muscles: [String], sets: Int)]) {
            self.date = date
            self.isDeload = isDeload
            self.entries = entries
        }
    }

    /// Les `count` dernières semaines, de la plus ancienne à celle en cours, sans remonter
    /// avant la première séance.
    public static func series(
        _ sessions: [Session], weeks count: Int, firstSession: Date?, now: Date, calendar: Calendar = .isoWeek
    ) -> [WeekVolume] {
        func monday(_ date: Date) -> Date { calendar.dateInterval(of: .weekOfYear, for: date)!.start }
        let current = monday(now)
        let first = firstSession.map(monday)
        let byWeek = Dictionary(grouping: sessions) { monday($0.date) }
        return (0..<max(count, 1)).reversed().compactMap { back in
            let start = monday(calendar.date(byAdding: .weekOfYear, value: -back, to: current)!)
            if let first, start < first, start != current { return nil }
            let found = byWeek[start] ?? []
            return WeekVolume(
                start: start, muscles: Volume.perMuscle(found.flatMap(\.entries)),
                hasSession: !found.isEmpty, isDeload: found.contains(where: \.isDeload),
                isIncomplete: start == current || start == first
            )
        }
    }

    /// Moyenne des semaines complètes, hors décharges et semaines sans séance.
    public static func average(_ weeks: [WeekVolume]) -> (muscles: [String: Double], count: Int) {
        let kept = weeks.filter(\.counts)
        guard !kept.isEmpty else { return ([:], 0) }
        let totals = kept.reduce(into: [String: Double]()) { result, week in
            for (muscle, sets) in week.muscles { result[muscle, default: 0] += sets }
        }
        return (totals.mapValues { $0 / Double(kept.count) }, kept.count)
    }
}

/// Cible hebdomadaire d'un muscle, en séries.
public struct Goal: Equatable, Sendable {
    public var minimum: Double
    public var maximum: Double
    public init(minimum: Double, maximum: Double) {
        self.minimum = minimum
        self.maximum = maximum
    }

    public static let standard = Goal(minimum: Volume.target.lowerBound, maximum: Volume.target.upperBound)

    /// Les muscles suivis ont la cible standard, sauf réglage. Une cible à zéro retire l'objectif.
    public static func resolved(_ custom: [String: Goal]) -> [String: Goal] {
        var result = Dictionary(uniqueKeysWithValues: Volume.tracked.map { ($0, standard) })
        for (muscle, goal) in custom { result[muscle] = goal.maximum > 0 ? goal : nil }
        return result
    }

    public enum Level: Equatable, Sendable { case none, underHalf, overHalf, reached, above }

    public func level(_ sets: Double) -> Level {
        if sets <= 0 { return .none }
        if sets > maximum { return .above }
        if sets >= minimum { return .reached }
        return sets < minimum / 2 ? .underHalf : .overHalf
    }
}

public enum ExerciseMetric: String, CaseIterable, Sendable {
    case weight, estimatedMax, reps, volume

    public func value(_ session: ExerciseSession) -> Double? {
        switch self {
        case .weight: session.topWeight
        case .estimatedMax: session.estimatedMax
        case .reps: session.totalReps > 0 ? Double(session.totalReps) : nil
        case .volume: session.volume > 0 ? session.volume : nil
        }
    }
}

public struct ChartPoint: Equatable, Sendable {
    public var date: Date
    public var value: Double
    public var isDeload: Bool
    /// Les points d'un même segment sont reliés ; un trou ouvre un nouveau segment.
    public var segment: Int

    public enum Grouping: Sendable { case session, week, month }

    /// Au-delà de 14 jours sans séance, la courbe s'interrompt (62 jours pour des mois).
    public static func series(
        _ history: [ExerciseSession], metric: ExerciseMetric, since: Date?, grouping: Grouping,
        calendar: Calendar = .isoWeek
    ) -> [ChartPoint] {
        let kept = history.filter { since == nil || $0.date >= since! }.sorted { $0.date < $1.date }
        var buckets: [(date: Date, values: [Double], deload: Bool)] = []
        for session in kept {
            guard let value = metric.value(session) else { continue }
            let date = switch grouping {
            case .session: session.date
            case .week: calendar.dateInterval(of: .weekOfYear, for: session.date)!.start
            case .month: calendar.dateInterval(of: .month, for: session.date)!.start
            }
            if grouping != .session, buckets.last?.date == date {
                buckets[buckets.count - 1].values.append(value)
                buckets[buckets.count - 1].deload = buckets[buckets.count - 1].deload && session.isDeload
            } else {
                buckets.append((date, [value], session.isDeload))
            }
        }
        let gap: TimeInterval = (grouping == .month ? 62 : 14) * 86_400
        var segment = 0
        return buckets.enumerated().map { index, bucket in
            if index > 0, bucket.date.timeIntervalSince(buckets[index - 1].date) > gap { segment += 1 }
            // Charge, 1RM : le meilleur du groupe. Reps et tonnage : le total.
            let value = metric == .weight || metric == .estimatedMax ? bucket.values.max()! : bucket.values.reduce(0, +)
            return ChartPoint(date: bucket.date, value: value, isDeload: bucket.deload, segment: segment)
        }
    }
}

/// Un record battu pendant la séance qui se termine.
public enum NewRecord: Equatable, Sendable {
    case weight(Double, reps: Int)
    case reps(Int, weight: Double?, previous: Int)

    /// Rien pendant les 3 premières séances : tout y serait un record. Les décharges sont ignorées.
    public static let minimumHistory = 3

    public static func detect(current: [PerformedSet], history: [ExerciseSession]) -> NewRecord? {
        let past = history.filter { !$0.isDeload }
        guard past.count >= minimumHistory else { return nil }
        let before = past.flatMap(\.recordSets)
        let done = current.filter { $0.reps > 0 && $0.kind.countsForRecords }
        if let top = done.compactMap(\.weight).max(), let old = before.compactMap(\.weight).max(), top > old {
            return .weight(top, reps: done.filter { $0.weight == top }.map(\.reps).max()!)
        }
        // Plus de reps qu'auparavant à une charge déjà utilisée ; la plus lourde d'abord.
        for set in done.sorted(by: { ($0.weight ?? 0, $0.reps) > ($1.weight ?? 0, $1.reps) }) {
            if let previous = before.filter({ $0.weight == set.weight }).map(\.reps).max(), set.reps > previous {
                return .reps(set.reps, weight: set.weight, previous: previous)
            }
        }
        return nil
    }
}

public enum SimilarSessions {
    /// Même programme, même nom, ou au moins 60 % d'exercices communs.
    public static func match(
        template: (UUID?, UUID?), name: (String, String), exercises: (Set<String>, Set<String>)
    ) -> Bool {
        if let a = template.0, let b = template.1 { return a == b }
        if name.0 == name.1 { return true }
        let union = exercises.0.union(exercises.1)
        return !union.isEmpty && Double(exercises.0.intersection(exercises.1).count) / Double(union.count) >= 0.6
    }
}
