import FitCore
import SwiftUI

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.06)).allowsHitTesting(false) }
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

struct WorkoutBanner<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.largeTitle.bold()).fontDesign(.rounded)
                    Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                }
                Spacer(minLength: 0)
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 48, weight: .bold))
                    .rotationEffect(.degrees(-32))
                    .foregroundStyle(Theme.accent.gradient)
                    .padding(.trailing, 8)
                    .accessibilityHidden(true)
            }
            content
        }
        .padding(20)
        .background {
            LinearGradient(colors: [Theme.card, Color(hex: 0x303924)], startPoint: .bottomLeading, endPoint: .topTrailing)
                .overlay(alignment: .topTrailing) {
                    ForEach(0..<5) { i in
                        Circle().stroke(Theme.accent.opacity(0.13), lineWidth: 1)
                            .frame(width: CGFloat(100 + i * 36))
                            .offset(x: CGFloat(-8 + i * 18), y: CGFloat(-2 - i * 18))
                    }
                }
                .clipShape(.rect(cornerRadius: 24))
        }
    }
}

struct SessionProgress: View {
    let session: WorkoutSession

    var body: some View {
        let sets = session.exercises.flatMap(\.sets)
        let done = sets.count { $0.completedAt != nil }
        HStack(spacing: 12) {
            ProgressView(value: Double(done), total: Double(max(1, sets.count)))
                .accessibilityHidden(true)
            Text("\(done) / \(formatSetCount(sets.count))")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(Theme.accent)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(done == 1 ? "1 série validée sur \(sets.count)" : "\(done) séries validées sur \(sets.count)")
        }
    }
}
