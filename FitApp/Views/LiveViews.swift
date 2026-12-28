import SwiftUI

struct MiniPlayerView: View {
    @State private var music = MusicController.shared

    var body: some View {
        if MusicController.isAvailable {
            Group {
                if music.authorized {
                    player
                } else if music.denied {
                    Text("Musique : autorise « Médias et Apple Music » dans Réglages > FitApp.")
                        .font(.caption).foregroundStyle(Theme.secondary)
                } else {
                    Button("Activer le lecteur Apple Music", systemImage: "music.note") { music.requestAccess() }
                        .frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.card, in: .rect(cornerRadius: 18))
            .onAppear { music.startIfAuthorized() }
        }
    }

    private var player: some View {
        HStack(spacing: 8) {
            Group {
                if let artwork = music.artwork {
                    Image(uiImage: artwork).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading) {
                Text(music.title ?? "Rien en lecture").font(.subheadline.bold()).lineLimit(1)
                Text(music.artist ?? "Apple Music").font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            control("backward.fill", "Précédent") { music.previous() }
            control(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause musique" : "Lecture") {
                music.playPause()
            }
            control("forward.fill", "Suivant") { music.next() }
        }
    }

    private func control(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Cœur en direct, affiché seulement si un appareil a été choisi.
struct HeartRateBadge: View {
    @State private var monitor = HeartRateMonitor.shared

    var body: some View {
        if monitor.hasSavedDevice {
            TimelineView(.periodic(from: .now, by: 2)) { timeline in
                let bpm = monitor.current(at: timeline.date)
                Label(bpm.map { "\($0) bpm" } ?? (monitor.state == .connected ? "— bpm" : "Reconnexion…"),
                      systemImage: "heart.fill")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(bpm == nil ? Theme.secondary : Theme.alert)
            }
            .onAppear { monitor.start() }
        }
    }
}
