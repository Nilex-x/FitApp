import Foundation

/// Une séance et les séries qui ont servi à établir un fait.
public struct SourceRef: Equatable, Hashable, Sendable {
    public var label: String
    public var lines: [String]

    public init(label: String, lines: [String]) {
        self.label = label
        self.lines = lines
    }
}

/// Un fait calculé : sa phrase, affichable sans modèle, sa règle et ses sources.
public struct Fact: Equatable, Identifiable, Sendable {
    public var id: String
    public var text: String
    public var rule: String
    public var sources: [SourceRef]

    public init(id: String, text: String, rule: String, sources: [SourceRef] = []) {
        self.id = id
        self.text = text
        self.rule = rule
        self.sources = sources
    }
}

public enum CoachFacts {
    public static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR")))
    }

    public static func describe(_ set: PerformedSet) -> String {
        (set.weight.map { "\(number($0)) kg × " } ?? "") + "\(set.reps) \(set.kind == .isometric ? "s" : "reps")"
    }

    static func source(_ session: ExerciseSession) -> SourceRef {
        SourceRef(label: "\(session.name) · \(day(session.date))", lines: session.sets.map(describe))
    }

    /// Le sens de l'évolution est fixé ici, jamais par le modèle.
    public static func progress(exercise: String, history: [ExerciseSession]) -> [Fact] {
        let sessions = history.filter { !$0.isDeload && !$0.sets.isEmpty }.sorted { $0.date < $1.date }
        guard !sessions.isEmpty else {
            return [Fact(id: "progress.none", text: "Aucune séance enregistrée pour \(exercise).", rule: "Décharges exclues.")]
        }
        var facts: [Fact] = []
        let window = Trend.window
        if sessions.count > window {
            let recent = Array(sessions.suffix(window)), before = Array(sessions.dropLast(window).suffix(window))
            let weighted = sessions.last?.topWeight != nil
            func best(_ list: [ExerciseSession]) -> Double? {
                list.compactMap { weighted ? $0.estimatedMax : $0.recordSets.map { Double($0.reps) }.max() }.max()
            }
            if let new = best(recent), let old = best(before) {
                let verdict = switch Trend.detect(history) {
                case .decline(let percent): "En baisse de \(percent) %"
                case .stagnation: "Stagnation"
                case nil: "En hausse"
                }
                let measure = weighted ? "1RM estimé" : "Meilleures répétitions"
                let unit = weighted ? " kg" : ""
                let compared = before.count == 1 ? "de la séance précédente" : "des \(before.count) précédentes"
                facts.append(Fact(
                    id: "progress.trend",
                    text: "\(verdict) sur \(exercise). \(measure) : \(number(new))\(unit), contre \(number(old))\(unit) avant.",
                    rule: "Meilleur des 3 dernières séances comparé au meilleur \(compared). 1RM estimé = charge × (1 + reps / 30). Décharges, échauffements, dropsets et rest-pause exclus.",
                    sources: (before + recent).map(source)))
            }
        } else {
            facts.append(Fact(id: "progress.short",
                              text: "Pas assez de recul sur \(exercise) : il faut au moins \(window + 1) séances.",
                              rule: "Décharges exclues.", sources: sessions.map(source)))
        }
        facts += records(exercise: exercise, history: sessions)
        return facts
    }

    public static func records(exercise: String, history: [ExerciseSession]) -> [Fact] {
        PersonalRecord.all(in: history.filter { !$0.isDeload }).compactMap { record in
            let text: String
            switch record.kind {
            case .weight:
                guard let set = record.set else { return nil }
                text = "Charge record sur \(exercise) : \(describe(set)), le \(day(record.session.date))."
            case .volume:
                text = "Plus gros tonnage sur \(exercise) : \(number(record.session.volume)) kg, le \(day(record.session.date))."
            case .reps:
                return nil
            }
            return Fact(id: "record.\(record.kind).\(exercise)", text: text,
                        rule: "Meilleure valeur hors décharges et échauffements.", sources: [source(record.session)])
        }
    }

    /// Les muscles sous leur objectif, le plus en retard d'abord.
    public static func neglected(volume: [String: Double], goals: [String: Goal], sources: [String: [SourceRef]]) -> [Fact] {
        let low = goals.filter { (volume[$0.key] ?? 0) < $0.value.minimum }
            .sorted { ((volume[$0.key] ?? 0) / max(1, $0.value.minimum), $0.key) < ((volume[$1.key] ?? 0) / max(1, $1.value.minimum), $1.key) }
        guard !low.isEmpty else {
            return [Fact(id: "muscle.none", text: "Tous les muscles suivis atteignent leur objectif.", rule: volumeRule)]
        }
        return low.map { muscle, goal in
            Fact(id: "muscle.\(muscle)",
                 text: "\(muscle) : \(number(volume[muscle] ?? 0)) série\((volume[muscle] ?? 0) < 2 ? "" : "s"), pour un objectif de \(number(goal.minimum)) à \(number(goal.maximum)).",
                 rule: volumeRule, sources: sources[muscle] ?? [])
        }
    }

    static let volumeRule = "Séries de travail des 7 derniers jours. Le muscle principal compte 1, les autres 0,5."
}

/// Refuse un texte qui contient un nombre absent des faits.
public enum NumberGuard {
    static func numbers(in text: String) -> [Double] {
        // « 1RM » désigne la mesure, pas une valeur.
        text.replacingOccurrences(of: "1RM", with: "")
            .matches(of: /\d+(?:[.,]\d+)?/)
            .compactMap { Double($0.output.replacingOccurrences(of: ",", with: ".")) }
    }

    public static func accepts(_ text: String, facts: [Fact]) -> Bool {
        // Les séparateurs de milliers des faits ne doivent pas couper les nombres.
        func joined(_ value: String) -> String {
            value.replacing(/(\d)[\u{00A0}\u{202F} ](?=\d{3}(?!\d))/) { String($0.output.1) }
        }
        let allowed = Set(facts.flatMap { numbers(in: joined($0.text)) })
        return numbers(in: joined(text)).allSatisfy(allowed.contains)
    }
}

/// Remplaçants : le code filtre et trie, le modèle ne fait que désigner.
public enum Alternatives {
    public struct Candidate: Equatable, Sendable {
        public var id: String
        public var name: String
        public var equipment: String
        public var mechanic: String?
        public var favorite: Bool
        public var avoided: Bool
        public var lastDone: Date?

        public init(id: String, name: String, equipment: String, mechanic: String?, favorite: Bool = false,
                    avoided: Bool = false, lastDone: Date? = nil) {
            self.id = id
            self.name = name
            self.equipment = equipment
            self.mechanic = mechanic
            self.favorite = favorite
            self.avoided = avoided
            self.lastDone = lastDone
        }
    }

    /// Ni évités ni sur un matériel pris. Favoris, puis déjà faits, puis même type de mouvement.
    public static func rank(_ candidates: [Candidate], mechanic: String?, busy: Set<String>) -> [Candidate] {
        candidates.filter { !$0.avoided && !busy.contains($0.equipment) }.sorted { a, b in
            if a.favorite != b.favorite { return a.favorite }
            if a.lastDone != b.lastDone { return (a.lastDone ?? .distantPast) > (b.lastDone ?? .distantPast) }
            if (a.mechanic == mechanic) != (b.mechanic == mechanic) { return a.mechanic == mechanic }
            return (a.name.count, a.name) < (b.name.count, b.name)
        }
    }
}

/// Raccourcit une séance du jour sans toucher au programme.
public enum SessionFit {
    public static let minimumSets = 2
    public static let minimumRest = 60

    public struct Item: Equatable, Sendable {
        public var id: Int
        public var name: String
        /// Le muscle principal d'abord.
        public var muscles: [String]
        public var sets: Int
        public var rest: Int
        public var isolation: Bool
        public var group: Int?

        public init(id: Int, name: String, muscles: [String], sets: Int, rest: Int, isolation: Bool, group: Int? = nil) {
            self.id = id
            self.name = name
            self.muscles = muscles
            self.sets = sets
            self.rest = rest
            self.isolation = isolation
            self.group = group
        }
    }

    public struct Change: Equatable, Sendable {
        public var id: Int
        public var text: String
    }

    public struct Plan: Equatable, Sendable {
        public var items: [Item]
        public var removed: [Int]
        public var changes: [Change]
        public var before, after: TimeInterval
        public var reached: Bool
    }

    /// 40 s par série, plus le repos ; dans un superset, un seul repos par tour.
    public static func duration(_ items: [Item]) -> TimeInterval {
        var total = 0.0, index = 0
        while index < items.count {
            var block = [items[index]]
            while let group = block[0].group, index + block.count < items.count, items[index + block.count].group == group {
                block.append(items[index + block.count])
            }
            total += Double(block.reduce(0) { $0 + $1.sets }) * SessionDuration.secondsPerSet
            total += Double(block.map(\.sets).max()!) * Double(block.map(\.rest).max()!)
            index += block.count
        }
        return total
    }

    public static func fit(_ items: [Item], minutes: Int, keepFirst: Bool = true, supersets: Bool = true) -> Plan {
        let target = Double(minutes) * 60
        var result = items, removed: [Int] = [], changes: [Change] = []
        let first = keepFirst ? items.first?.id : nil
        var long: Bool { duration(result) > target }

        // 1. Enchaîner deux exercices d'isolation voisins.
        var paired: [(Item, Item)] = []
        if supersets {
            var group = (items.compactMap(\.group).max() ?? 0) + 1
            var i = 0
            while long, i + 1 < result.count {
                let a = result[i], b = result[i + 1]
                if a.isolation, b.isolation, a.group == nil, b.group == nil, a.id != first {
                    result[i].group = group
                    result[i + 1].group = group
                    paired.append((a, b))
                    group += 1
                    i += 2
                } else {
                    i += 1
                }
            }
        }
        // 2. Retirer, depuis la fin, l'isolation d'un muscle déjà travaillé.
        for item in result.reversed() where long && item.isolation && item.id != first {
            guard let index = result.firstIndex(where: { $0.id == item.id }), let muscle = item.muscles.first,
                  result[..<index].contains(where: { $0.muscles.first == muscle }) else { continue }
            result.remove(at: index)
            removed.append(item.id)
            changes.removeAll { $0.id == item.id }
            changes.append(Change(id: item.id, text: "\(item.name) retiré : \(muscle) déjà travaillé"))
        }
        // 3. Une série de moins, tour après tour, en commençant par la fin.
        var reduced: [Int: Int] = [:]
        var progressed = true
        while long, progressed {
            progressed = false
            for index in result.indices.reversed() where long && result[index].id != first && result[index].sets > minimumSets {
                reduced[result[index].id, default: result[index].sets] += 0
                result[index].sets -= 1
                progressed = true
            }
        }
        for item in result {
            if let was = reduced[item.id] { changes.append(Change(id: item.id, text: "\(item.name) : \(was) → \(item.sets) séries")) }
        }
        // 4. Repos plus court, sur l'isolation seulement.
        for index in result.indices where long && result[index].isolation && result[index].id != first && result[index].rest > minimumRest {
            changes.append(Change(id: result[index].id, text: "\(result[index].name) : repos \(result[index].rest) → \(minimumRest) s"))
            result[index].rest = minimumRest
        }
        // Un superset dont un seul membre reste n'en est plus un.
        let groups = Superset.normalize(result.map(\.group))
        for index in result.indices { result[index].group = groups[index] }
        // Annoncé à la fin : l'étape 2 a pu retirer l'un des deux.
        changes.insert(contentsOf: paired.filter { a, b in !removed.contains(a.id) && !removed.contains(b.id) }
            .map { a, b in Change(id: a.id, text: "\(a.name) et \(b.name) en superset") }, at: 0)
        return Plan(items: result, removed: removed, changes: changes,
                    before: duration(items), after: duration(result), reached: !long)
    }
}
