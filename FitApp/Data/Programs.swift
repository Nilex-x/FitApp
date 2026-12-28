import FitCore
import Foundation
import SwiftData

extension Program {
    var cycle: [CycleWeek] {
        get { cycleData.flatMap { try? JSONDecoder().decode([CycleWeek].self, from: $0) } ?? [] }
        set { cycleData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    var ordered: [WorkoutTemplate] { templates.sorted { $0.position < $1.position } }

    /// La semaine du cycle pour une date, nil sans cycle.
    func currentWeek(now: Date = .now) -> (index: Int, week: CycleWeek)? {
        let weeks = cycle
        guard weeks.count > 1, let cycleStart else { return nil }
        let index = CycleWeek.index(start: cycleStart, now: now, length: weeks.count)
        return (index, weeks[index])
    }
}

extension Array where Element == WorkoutTemplate {
    /// Les séances du programme actif.
    var active: [WorkoutTemplate] { filter { $0.program?.isActive != false } }
}

extension Recommendation {
    /// Le conseil porte sur la charge de référence ; la semaine de cycle l'ajuste.
    func adjusted(load: Double, step: Double) -> Recommendation {
        guard load != 0 else { return self }
        let week = CycleWeek(load: load)
        var result = self
        switch advice {
        case .increase(let weight, let reps): result.advice = .increase(weight: week.apply(to: weight, step: step), reps: reps)
        case .keep(let weight): result.advice = .keep(weight: weight.map { week.apply(to: $0, step: step) })
        }
        return result
    }
}

/// Matériel disponible. Rien de coché : tout est disponible.
enum Equipment {
    static let all = Set(Catalog.equipmentNames.values).sorted()
    static let key = "equipment"

    static var selected: Set<String> {
        get { Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: "|").map(String.init)) }
        set { UserDefaults.standard.set(newValue.sorted().joined(separator: "|"), forKey: key) }
    }

    static func allows(_ name: String, selected: Set<String> = Equipment.selected) -> Bool {
        selected.isEmpty || name == "Poids du corps" || selected.contains(name)
    }
}

/// Un programme, ou quelques séances, à échanger sans le carnet.
struct ProgramFile: Codable {
    static let currentVersion = 1
    var fitappProgram = ProgramFile.currentVersion
    var name: String
    var cycle: [CycleWeek]?
    var exercises: [Backup.ExerciseData]
    var templates: [Backup.TemplateData]

    static func decode(_ data: Data) throws -> ProgramFile {
        guard let file = try? JSONDecoder().decode(ProgramFile.self, from: data) else {
            throw Backup.Failure.invalid("ce fichier n’est pas un programme FitApp")
        }
        guard file.fitappProgram <= currentVersion else { throw Backup.Failure.newerVersion }
        // Mêmes bornes qu'une sauvegarde.
        try Backup(createdAt: .now, exercises: file.exercises, templates: file.templates, sessions: [], weights: [],
                   programs: [.init(uid: UUID(), name: file.name, position: 0, isActive: false, isArchived: false,
                                    cycle: file.cycle)]).validate()
        return file
    }
}

@MainActor
extension Store {
    static func programs(_ context: ModelContext) throws -> [Program] {
        try context.fetch(FetchDescriptor<Program>(sortBy: [SortDescriptor(\.position)]))
    }

    /// Il y a toujours un programme actif, et aucune séance n'en est orpheline.
    static func ensureProgram(_ context: ModelContext, save: Bool = true) throws {
        var all = try programs(context)
        if all.isEmpty {
            let program = Program(name: "Programme principal", position: 0)
            context.insert(program)
            all = [program]
        }
        let active = all.first { $0.isActive && !$0.isArchived } ?? all.first { !$0.isArchived } ?? all[0]
        for program in all {
            program.isActive = program === active
            if program === active { program.isArchived = false }
        }
        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) where template.program == nil {
            template.program = active
        }
        if save { try context.save() }
    }

    static func activate(_ program: Program, in context: ModelContext, now: Date = .now) {
        for other in (try? programs(context)) ?? [] { other.isActive = other === program }
        program.isArchived = false
        // Un cycle repart de sa première semaine à l'activation.
        if !program.cycle.isEmpty { program.cycleStart = now }
        context.saveReporting()
    }

    /// Le programme actif ne s'archive ni ne se supprime.
    static func archive(_ program: Program, _ archived: Bool, in context: ModelContext) {
        guard !program.isActive else { return }
        program.isArchived = archived
        context.saveReporting()
    }

    static func delete(_ program: Program, in context: ModelContext) {
        guard !program.isActive else { return }
        context.delete(program)
        context.saveReporting()
    }

    @discardableResult
    static func newProgram(_ name: String, in context: ModelContext) throws -> Program {
        let program = Program(name: name, position: (try programs(context).map(\.position).max() ?? -1) + 1)
        context.insert(program)
        context.saveReporting()
        return program
    }

    @discardableResult
    static func duplicate(_ program: Program, in context: ModelContext) throws -> Program {
        let copy = try newProgram("\(program.name) (copie)", in: context)
        copy.cycle = program.cycle
        for source in program.ordered {
            let template = WorkoutTemplate(name: source.name, weekdays: source.weekdays, position: source.position)
            context.insert(template)
            template.program = copy
            for item in source.ordered {
                let other = TemplateExercise(position: item.position, sets: item.sets, repMin: item.repMin,
                                             repMax: item.repMax, restSeconds: item.restSeconds,
                                             supersetGroup: item.supersetGroup)
                context.insert(other)
                other.kind = item.kind
                other.exercise = item.exercise
                other.template = template
            }
        }
        context.saveReporting()
        return copy
    }

    static func export(_ templates: [WorkoutTemplate], name: String, cycle: [CycleWeek]) throws -> Data {
        var exercises: [String: Backup.ExerciseData] = [:]
        let data = templates.map { template in
            Backup.TemplateData(name: template.name, weekdays: template.weekdays, position: template.position,
                                items: template.ordered.compactMap { item in
                guard let exercise = item.exercise else { return nil }
                // Ni notes ni réglages de machine : ils sont personnels.
                exercises[exercise.key] = .init(key: exercise.key, name: exercise.name, muscles: exercise.muscles,
                                                equipment: exercise.equipment, increment: exercise.increment,
                                                progression: exercise.progression)
                return .init(exercise: exercise.key, position: item.position, sets: item.sets, repMin: item.repMin,
                             repMax: item.repMax, restSeconds: item.restSeconds,
                             supersetGroup: item.supersetGroup, kind: item.kind)
            })
        }
        return try JSONEncoder().encode(ProgramFile(
            name: name, cycle: cycle.isEmpty ? nil : cycle,
            exercises: exercises.values.sorted { $0.key < $1.key }, templates: data))
    }

    /// Ajoute les séances à `program`, ou crée un programme inactif. Les exercices déjà connus sont gardés tels quels.
    static func importFile(_ file: ProgramFile, into program: Program? = nil, in context: ModelContext) throws {
        // Tout ou rien : ce qui attendait est écrit d'abord, puis un échec annule l'import entier.
        try context.save()
        do {
            try add(file, into: program, in: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func add(_ file: ProgramFile, into program: Program?, in context: ModelContext) throws {
        let target: Program
        if let program {
            target = program
        } else {
            target = Program(name: file.name, position: (try programs(context).map(\.position).max() ?? -1) + 1)
            context.insert(target)
            target.cycle = file.cycle ?? []
        }
        var exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.key, $0) })
        for data in file.exercises where exercises[data.key] == nil {
            let exercise = Exercise(key: data.key, name: data.name, muscles: data.muscles,
                                    equipment: data.equipment, increment: data.increment)
            context.insert(exercise)
            exercise.progression = data.progression
            exercises[data.key] = exercise
        }
        var position = (target.templates.map(\.position).max() ?? -1) + 1
        for data in file.templates.sorted(by: { $0.position < $1.position }) {
            let template = WorkoutTemplate(name: data.name, weekdays: data.weekdays, position: position)
            context.insert(template)
            template.program = target
            position += 1
            for value in data.items {
                let item = TemplateExercise(position: value.position, sets: value.sets, repMin: value.repMin,
                                            repMax: value.repMax, restSeconds: value.restSeconds,
                                            supersetGroup: value.supersetGroup)
                context.insert(item)
                item.kind = value.kind
                item.exercise = exercises[value.exercise]
                item.template = template
            }
        }
    }

    /// Une séance prévue plus tôt cette semaine, ni faite depuis ni écartée.
    static func missedSession(
        _ templates: [WorkoutTemplate], days: [PlannedDay], sessions: [WorkoutSession], dismissed: Int, now: Date = .now
    ) -> (day: Int, date: Date, template: WorkoutTemplate)? {
        let calendar = Calendar.isoWeek
        let week = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        var date = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        while date >= week {
            let key = calendar.dayKey(date)
            if key > dismissed, let name = days.first(where: { $0.day == key })?.workout,
               let template = templates.first(where: { $0.name == name }),
               !sessions.contains(where: { $0.name == name && $0.startedAt >= date }) {
                return (key, date, template)
            }
            date = calendar.date(byAdding: .day, value: -1, to: date)!
        }
        return nil
    }

    /// Le premier jour à venir sans rien de prévu.
    static func nextFreeDay(_ templates: [WorkoutTemplate], days: [PlannedDay], now: Date = .now) -> Date? {
        let calendar = Calendar.isoWeek
        return (1...14).lazy
            .map { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now))! }
            .first { template(on: $0, templates, days: days) == nil }
    }
}
