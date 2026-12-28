import FitCore
import SwiftUI

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 18))
    }

    func screenBackground() -> some View {
        scrollContentBackground(.hidden).background(Theme.background)
    }
}

struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Theme.background)
                .background(Theme.accent, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

func formatSetCount(_ count: Int) -> String {
    "\(count) série\(count > 1 ? "s" : "")"
}

func formatWeight(_ kg: Double?) -> String {
    guard let kg else { return "—" }
    return kg.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
}

extension LoadAdvice {
    var message: String {
        switch self {
        case .increase(let weight, let reps): "Monte à \(formatWeight(weight)) kg et repars à \(reps) reps"
        case .keep(let weight?): "Garde \(formatWeight(weight)) kg"
        case .keep(nil): "Pas de charge notée : vise le haut de la fourchette"
        }
    }
}
