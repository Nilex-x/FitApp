import SwiftUI

/// Mobilité à faire avant la séance, à l'élastique. Ce ne sont pas des séries : rien n'est
/// compté dans le volume, les records ou la progression.
struct MobilityWarmup {
    struct Move: Identifiable {
        let name: String
        let dose: String
        var id: String { name }
    }

    let moves: [Move]
    let video: URL

    /// Échauffement de la séance, reconnue à son nom. Nil : aucun.
    static func forSession(named name: String) -> MobilityWarmup? {
        guard name == "Push" else { return nil }
        // D'après « Essaye cet échauffement », de Fleckinho.
        return MobilityWarmup(moves: [
            Move(name: "Mobilisation des épaules", dose: "1 × 15"),
            Move(name: "Coiffe des rotateurs", dose: "2 × 10 par bras"),
            Move(name: "Ouverture de cage", dose: "1 × 10"),
        ], video: URL(string: "https://www.youtube.com/shorts/yNE-ZEKUfnk")!)
    }
}

struct WarmupCard: View {
    let warmup: MobilityWarmup
    /// Mouvements cochés, gardés si la séance est fermée puis rouverte.
    @AppStorage private var done: String

    init(warmup: MobilityWarmup, startedAt: Date) {
        self.warmup = warmup
        _done = AppStorage(wrappedValue: "", "warmupDone-\(Int(startedAt.timeIntervalSince1970))")
    }

    private var checked: Set<String> { Set(done.split(separator: "|").map(String.init)) }

    var body: some View {
        // Replié par défaut : déplié, il repousserait la série en cours hors de l'écran.
        DisclosureGroup {
            ForEach(warmup.moves) { move in
                let isDone = checked.contains(move.id)
                Button {
                    done = checked.symmetricDifference([move.id]).joined(separator: "|")
                } label: {
                    HStack {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isDone ? Theme.accent : Theme.secondary)
                        Text(move.name)
                        Spacer()
                        Text(move.dose).foregroundStyle(Theme.secondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isDone ? .isSelected : [])
            }
            Link("Voir la vidéo", destination: warmup.video)
                .font(.subheadline).frame(minHeight: 44)
        } label: {
            HStack {
                Label("Échauffement à l'élastique", systemImage: "flame")
                    .font(.headline).foregroundStyle(Theme.alert)
                Spacer()
                Text("\(warmup.moves.filter { checked.contains($0.id) }.count)/\(warmup.moves.count)")
                    .foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }
}
