import CoreBluetooth
import FitCore
import SwiftData
import SwiftUI

/// Écran « Santé et montre ».
struct HealthView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyWeight.date, order: .reverse) private var weights: [BodyWeight]
    @State private var monitor = HeartRateMonitor.shared
    @State private var enabled = HealthService.isEnabled
    @State private var heart: (bpm: Int, date: Date)?
    @State private var sleep: TimeInterval?
    @State private var error: String?
    @State private var writes = HealthSync.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                liveCard
                healthCard
                if !writes.entries.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Séances envoyées dans Santé").font(.headline)
                        ForEach(writes.entries.prefix(10)) { HealthWriteRow(entry: $0) }
                    }
                    .card()
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Santé et montre")
        .task { await load() }
    }

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cœur en direct (Bluetooth)").font(.headline)
            Text("Active « Share heart rate » dans Google Health, puis cherche ton appareil.")
                .font(.caption).foregroundStyle(Theme.secondary)
            switch monitor.state {
            case .idle:
                PrimaryButton(title: monitor.hasSavedDevice ? "Reconnecter" : "Chercher un appareil") { monitor.start() }
            case .searching:
                HStack { ProgressView(); Text("Recherche…") }
                ForEach(monitor.devices, id: \.identifier) { device in
                    Button(device.name ?? "Appareil sans nom") { monitor.connect(device) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.bordered)
                }
            case .connecting:
                HStack { ProgressView(); Text("Connexion…") }
            case .connected:
                Label("Connecté", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                HeartRateBadge()
            case .unavailable(let reason):
                Text(reason).foregroundStyle(Theme.alert)
            }
            if monitor.hasSavedDevice || monitor.state == .searching {
                Button("Oublier l'appareil", role: .destructive) { monitor.forget() }.frame(minHeight: 44)
            }
        }
        .card()
    }

    private var healthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apple Santé").font(.headline)
            if enabled {
                row("Dernier cœur", heart.map { "\($0.bpm) bpm · \($0.date.formatted(.relative(presentation: .named)))" })
                row("Sommeil la nuit dernière", sleep.map { "\(Int($0) / 3600) h \(Int($0) % 3600 / 60) min" })
                row("Dernier poids", weights.first.map { "\(formatWeight($0.kg)) kg" })
                Text("Tes séances terminées sont enregistrées dans Santé. Si tout reste vide, vérifie Santé > profil > Apps > FitApp.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            } else {
                Text("Lire ton cœur, ton sommeil et ton poids, et enregistrer tes séances.")
            }
            PrimaryButton(title: enabled ? "Revoir les autorisations" : "Connecter Apple Santé") {
                Task {
                    do {
                        try await HealthService.connect()
                        enabled = HealthService.isEnabled
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
            if let error { Text(error).foregroundStyle(Theme.alert) }
        }
        .card()
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.secondary)
            Spacer()
            Text(value ?? "aucune donnée")
        }
    }

    private func load() async {
        if monitor.hasSavedDevice { monitor.start() }
        guard enabled else { return }
        await HealthService.importWeights(into: context)
        heart = await HealthService.latestHeartRate()
        sleep = await HealthService.lastNightSleep()
    }
}
