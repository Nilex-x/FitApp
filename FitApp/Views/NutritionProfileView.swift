import FitCore
import SwiftData
import SwiftUI

/// Les informations du calculateur, avec leur résultat en direct.
struct NutritionProfileView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [NutritionProfile]
    @Query(sort: \BodyWeight.date, order: .reverse) private var weights: [BodyWeight]

    @State private var loaded = false
    @State private var weight = ""
    @State private var bodyFat = ""
    @State private var activity = 1.55
    @State private var surplus = "5"
    @State private var deficit = "10"
    @State private var protein = "1,7"
    @State private var fat = "0,8"
    @State private var goal = NutritionGoal.bulk
    @State private var followsWeighIns = true

    private var lastWeight: Double? { weights.first?.kg }

    private func value(_ text: String, in range: ClosedRange<Double>) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".")).flatMap { range.contains($0) ? $0 : nil }
    }

    /// Nil tant qu'une information manque ou sort des bornes.
    private var profile: NutritionProfile? {
        let followed = followsWeighIns ? lastWeight : nil
        guard let kg = followed ?? value(weight, in: 30...300),
              let body = value(bodyFat, in: 3...60),
              let up = value(surplus, in: 0...50), let down = value(deficit, in: 0...50),
              let p = value(protein, in: 0.5...4), let f = value(fat, in: 0.3...3) else { return nil }
        return NutritionProfile(weightKg: kg, bodyFat: body / 100, activity: activity, surplus: up / 100,
                                deficit: down / 100, proteinPerKg: p, fatPerKg: f, goal: goal.rawValue,
                                followsWeighIns: followsWeighIns)
    }

    var body: some View {
        Form {
            Section("Toi") {
                if let lastWeight {
                    Toggle("Suivre ma dernière pesée (\(formatWeight(lastWeight)) kg)", isOn: $followsWeighIns)
                }
                if !followsWeighIns || lastWeight == nil {
                    field("Poids (kg)", $weight)
                }
                field("Taux de graisse (%)", $bodyFat)
                Picker("Activité", selection: $activity) {
                    ForEach(ActivityLevel.all, id: \.value) { level in
                        Text("×\(formatWeight(level.value)) · \(level.label)").tag(level.value)
                    }
                }
                .pickerStyle(.navigationLink)
                Link("Estimer le taux de graisse (hommes)",
                     destination: URL(string: "https://fitandhealthyathome.files.wordpress.com/2014/08/body-fat-infographic3t.jpg")!)
                Link("Estimer le taux de graisse (femmes)",
                     destination: URL(string: "https://i.pinimg.com/564x/87/eb/b1/87ebb15ba53b5cc7e281813dcf1a66d9--woman-body-girl-body.jpg")!)
            }
            Section("Objectif") {
                Picker("Objectif", selection: $goal) {
                    ForEach(NutritionGoal.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                field("Surplus prise de masse (%)", $surplus)
                Text("Entre 5 et 10 % recommandé.").font(.caption).foregroundStyle(Theme.secondary)
                field("Déficit sèche (%)", $deficit)
                Text("Entre 10 et 25 % recommandé.").font(.caption).foregroundStyle(Theme.secondary)
            }
            Section("Grammes par kilo de masse sèche") {
                field("Protéines", $protein)
                Text("Entre 1,5 et 2,3. Plus haut si tu es déjà sec avec un gros déficit.")
                    .font(.caption).foregroundStyle(Theme.secondary)
                field("Lipides", $fat)
                Text("0,7 est un bon minimum.").font(.caption).foregroundStyle(Theme.secondary)
            }
            if let profile {
                let body = profile.body(lastWeight: lastWeight)
                Section("Maintenance") {
                    LabeledContent("Calories", value: "\(Int(body.maintenance.rounded())) kcal")
                }
                ForEach(NutritionGoal.allCases, id: \.self) { goal in
                    result(body.plan(goal), title: goal.label)
                }
            } else {
                Section {
                    Text("Remplis le poids et le taux de graisse (3 à 60 %) pour voir le calcul.")
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Mon profil")
        .toolbar {
            Button("Enregistrer", action: save).disabled(profile == nil)
        }
        .onAppear(perform: load)
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func result(_ plan: NutritionPlan, title: String) -> some View {
        Section("\(title) · \(Int(plan.calories)) kcal") {
            macro("Protéines", plan.target.protein, plan.shares.protein)
            macro("Glucides", plan.target.carbs, plan.shares.carbs)
            macro("Lipides", plan.target.fat, plan.shares.fat)
            if plan.overflows {
                Text("Les protéines et les lipides dépassent les calories visées : baisse un coefficient.")
                    .foregroundStyle(Theme.alert)
            }
        }
    }

    private func macro(_ label: String, _ grams: Double, _ share: Double) -> some View {
        LabeledContent(label, value: "\(Int(grams)) g · \(Int((share * 100).rounded())) %")
    }

    private func load() {
        // Une seule fois : revenir du choix d'activité ne doit pas effacer la saisie.
        guard !loaded else { return }
        loaded = true
        guard let saved = profiles.first else { return }
        weight = formatWeight(saved.weightKg)
        bodyFat = formatWeight(saved.bodyFat * 100)
        activity = saved.activity
        surplus = formatWeight(saved.surplus * 100)
        deficit = formatWeight(saved.deficit * 100)
        protein = formatWeight(saved.proteinPerKg)
        fat = formatWeight(saved.fatPerKg)
        goal = saved.nutritionGoal
        followsWeighIns = saved.followsWeighIns
    }

    private func save() {
        guard let profile else { return }
        for old in profiles { context.delete(old) }
        context.insert(profile)
        context.saveReporting()
        dismiss()
    }
}
