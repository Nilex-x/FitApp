import FitCore
import SwiftData
import SwiftUI

private func whole(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "fr_FR")))
}

private func summary(_ values: Macros) -> String {
    "P \(whole(values.protein)) g · G \(whole(values.carbs)) g · L \(whole(values.fat)) g"
}

/// Accepte la virgule comme le point.
private func number(_ text: String) -> Double? {
    Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
}

private struct NumberRow: View {
    let label: String
    @Binding var text: String

    var body: some View {
        LabeledContent(label) {
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct Gauge: View {
    let label: String
    let value: Double
    let target: Double
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text("\(whole(value)) / \(whole(target)) \(unit)").monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .font(.subheadline)
            ProgressView(value: min(value, max(target, 1)), total: max(target, 1))
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Le journal d'un jour : objectif, repas et totaux.
struct NutritionView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [NutritionProfile]
    @Query(sort: \BodyWeight.date, order: .reverse) private var weights: [BodyWeight]
    @Query(sort: \FoodEntry.createdAt) private var entries: [FoodEntry]
    @Environment(\.scenePhase) private var scenePhase
    /// Jour consulté. Nil : aujourd'hui, qui change à minuit.
    @State private var picked: Date?
    @State private var now = Date.now
    @State private var addingTo: Meal?
    @State private var editing: FoodEntry?
    @State private var quantity = ""

    private struct Meal: Identifiable { let id: Int }
    private var date: Date { picked ?? now }
    private var day: Int { Calendar.isoWeek.dayKey(date) }

    var body: some View {
        let today = entries.filter { $0.day == day }
        List {
            Section {
                dayPicker
                if let profile = profiles.first {
                    target(profile, eaten: today.total)
                } else {
                    NavigationLink("Remplir mon profil") { NutritionProfileView() }
                }
            }
            .listRowBackground(Theme.card)
            ForEach(Store.meals, id: \.self) { meal in
                section(meal, entries: today.filter { $0.meal == meal })
            }
        }
        .screenBackground()
        .navigationTitle("Calories")
        .onAppear { now = .now }
        .onChange(of: scenePhase) { now = .now }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            now = .now
        }
        .toolbar {
            NavigationLink { FoodListView() } label: { Label("Aliments", systemImage: "carrot") }
            NavigationLink { NutritionProfileView() } label: { Label("Profil", systemImage: "person.crop.circle") }
        }
        .sheet(item: $addingTo) { meal in FoodPickerView(day: day, meal: meal.id) }
        .alert(editing?.name ?? "", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Quantité", text: $quantity).keyboardType(.decimalPad)
            Button("Enregistrer") {
                if let value = number(quantity), value > 0, value <= 100_000 {
                    editing?.quantity = value
                    context.saveReporting()
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Quantité en \(editing?.foodUnit == .piece ? "pièces" : editing?.unit ?? "g")")
        }
    }

    private var dayPicker: some View {
        HStack {
            Button("Jour précédent", systemImage: "chevron.left") { move(-1) }
            Spacer()
            Text(Calendar.isoWeek.isDateInToday(date) ? "Aujourd’hui"
                 : date.formatted(.dateTime.weekday(.wide).day().month().locale(Locale(identifier: "fr_FR"))))
                .font(.headline)
            Spacer()
            Button("Jour suivant", systemImage: "chevron.right") { move(1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .frame(minHeight: 44)
    }

    @ViewBuilder
    private func target(_ profile: NutritionProfile, eaten: Macros) -> some View {
        let plan = profile.body(lastWeight: weights.first?.kg).plan(profile.nutritionGoal)
        let remaining = plan.calories - eaten.kcal
        Text(remaining >= 0 ? "Reste \(whole(remaining)) kcal" : "\(whole(-remaining)) kcal au-dessus")
            .font(.title2.bold()).foregroundStyle(remaining >= 0 ? Theme.accent : Theme.alert)
        Gauge(label: "Calories", value: eaten.kcal, target: plan.calories, unit: "kcal")
        Gauge(label: "Protéines", value: eaten.protein, target: plan.target.protein, unit: "g")
        Gauge(label: "Glucides", value: eaten.carbs, target: plan.target.carbs, unit: "g")
        Gauge(label: "Lipides", value: eaten.fat, target: plan.target.fat, unit: "g")
    }

    private func section(_ meal: Int, entries: [FoodEntry]) -> some View {
        Section {
            ForEach(entries) { entry in
                Button {
                    quantity = formatWeight(entry.quantity)
                    editing = entry
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.name)
                            Text("\(formatWeight(entry.quantity)) \(entry.unit) · \(summary(entry.consumed))")
                                .font(.caption).foregroundStyle(Theme.secondary)
                        }
                        Spacer()
                        Text("\(whole(entry.consumed.kcal)) kcal").monospacedDigit()
                    }
                }
                .foregroundStyle(Theme.text)
                .swipeActions {
                    Button("Supprimer", role: .destructive) {
                        context.delete(entry)
                        context.saveReporting()
                    }
                }
            }
            Button(meal == 4 ? "Ajouter à la collation" : "Ajouter au repas \(meal)", systemImage: "plus") { addingTo = Meal(id: meal) }
            if entries.isEmpty {
                let previous = Store.previousMeal(meal, before: day, in: context)
                if !previous.isEmpty {
                    Button("Reprendre \(meal == 4 ? "la dernière collation" : "le dernier repas \(meal)") (\(whole(previous.total.kcal)) kcal)",
                           systemImage: "arrow.counterclockwise") {
                        Store.copy(previous, to: day, in: context)
                    }
                }
            }
        } header: {
            HStack {
                Text(Store.mealName(meal))
                Spacer()
                if !entries.isEmpty { Text("\(whole(entries.total.kcal)) kcal") }
            }
        }
        .listRowBackground(Theme.card)
    }

    private func move(_ days: Int) {
        let next = Calendar.isoWeek.date(byAdding: .day, value: days, to: date) ?? date
        picked = Calendar.isoWeek.isDate(next, inSameDayAs: now) ? nil : next
    }
}

/// Choisir un aliment, puis sa quantité.
private struct FoodPickerView: View {
    let day: Int
    let meal: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]
    @State private var search = ""
    @State private var selected: Food?
    @State private var quantity = ""

    var body: some View {
        NavigationStack {
            List(foods.filter { search.isEmpty || $0.name.localizedStandardContains(search) }) { food in
                Button {
                    quantity = formatWeight(food.foodUnit.reference)
                    selected = food
                } label: {
                    VStack(alignment: .leading) {
                        Text(food.name)
                        Text("\(whole(food.kcal)) kcal · \(food.foodUnit.basis)")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
                .foregroundStyle(Theme.text)
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Aliment")
            .navigationTitle(Store.mealName(meal))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { FoodEditor(food: nil) } label: { Label("Nouvel aliment", systemImage: "plus") }
                }
            }
            .alert(selected?.name ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
                TextField("Quantité", text: $quantity).keyboardType(.decimalPad)
                Button("Ajouter") {
                    if let food = selected, let value = number(quantity), value > 0, value <= 100_000 {
                        Store.log(food, quantity: value, day: day, meal: meal, in: context)
                        dismiss()
                    }
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text(selected?.foodUnit == .piece ? "Nombre de pièces" : "Quantité en \(selected?.unit ?? "g")")
            }
        }
    }
}

private struct FoodListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Food.name) private var foods: [Food]
    @State private var search = ""

    var body: some View {
        List {
            ForEach(foods.filter { search.isEmpty || $0.name.localizedStandardContains(search) }) { food in
                NavigationLink {
                    FoodEditor(food: food)
                } label: {
                    VStack(alignment: .leading) {
                        Text(food.name)
                        Text("\(whole(food.kcal)) kcal · \(summary(food.values)) · \(food.foodUnit.basis)")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
                .swipeActions {
                    Button("Supprimer", role: .destructive) {
                        context.delete(food)
                        context.saveReporting()
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .searchable(text: $search, prompt: "Aliment")
        .navigationTitle("Aliments")
        .toolbar {
            NavigationLink { FoodEditor(food: nil) } label: { Label("Nouvel aliment", systemImage: "plus") }
        }
    }
}

private struct FoodEditor: View {
    let food: Food?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var foods: [Food]
    @State private var name = ""
    @State private var unit = FoodUnit.gram
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var kcal = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var taken: Bool {
        foods.contains { $0 !== food && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
    }
    /// Un champ vide vaut zéro, sauf les calories.
    private var values: Macros? {
        let parsed = [protein, carbs, fat].map { $0.isEmpty ? 0 : number($0) }
        guard let p = parsed[0], let c = parsed[1], let f = parsed[2], let k = number(kcal),
              [p, c, f, k].allSatisfy({ (0...100_000).contains($0) }) else { return nil }
        return Macros(protein: p, carbs: c, fat: f, kcal: k)
    }

    var body: some View {
        Form {
            Section {
                TextField("Nom", text: $name)
                Picker("Valeurs pour", selection: $unit) {
                    ForEach(FoodUnit.allCases, id: \.self) { Text($0.basis).tag($0) }
                }
                if taken { Text("Ce nom existe déjà.").foregroundStyle(Theme.alert) }
            }
            Section {
                NumberRow(label: "Calories (kcal)", text: $kcal)
                NumberRow(label: "Protéines (g)", text: $protein)
                NumberRow(label: "Glucides (g)", text: $carbs)
                NumberRow(label: "Lipides (g)", text: $fat)
            }
        }
        .screenBackground()
        .navigationTitle(food == nil ? "Nouvel aliment" : "Modifier")
        .toolbar {
            Button("Enregistrer", action: save).disabled(trimmed.isEmpty || taken || values == nil)
        }
        .onAppear {
            guard let food, name.isEmpty else { return }
            name = food.name
            unit = food.foodUnit
            protein = formatWeight(food.protein)
            carbs = formatWeight(food.carbs)
            fat = formatWeight(food.fat)
            kcal = formatWeight(food.kcal)
        }
    }

    private func save() {
        guard let values else { return }
        let target = food ?? Food(name: "", unit: "g", protein: 0, carbs: 0, fat: 0, kcal: 0)
        if food == nil { context.insert(target) }
        target.name = trimmed
        target.unit = unit.rawValue
        target.protein = values.protein
        target.carbs = values.carbs
        target.fat = values.fat
        target.kcal = values.kcal
        context.saveReporting()
        dismiss()
    }
}
