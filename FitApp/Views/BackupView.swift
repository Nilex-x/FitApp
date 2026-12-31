import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Fichier remis au sélecteur d'iOS : « Fichiers », iCloud Drive, AirDrop…
struct ExportFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

extension Backup: Identifiable {
    var id: Date { createdAt }
}

struct BackupView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("lastBackup") private var lastBackup = 0.0
    @AppStorage("restoreCount") private var restoreCount = 0
    @AppStorage("backupEvery") private var backupEvery = 5
    @State private var file: ExportFile?
    @State private var type = UTType.json
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: Backup?
    @State private var message: String?
    @AppStorage(ExternalBackup.nameKey) private var folderName: String?
    @AppStorage(ExternalBackup.dateKey) private var automaticDate = 0.0
    @AppStorage(ExternalBackup.errorKey) private var automaticError: String?
    @State private var choosingFolder = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                automaticCard
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sauvegarder").font(.headline)
                    Text("Programmes, carnet, corbeille, pesées, nutrition et préférences. Le fichier n'est pas chiffré. Range-le hors de l'app, par exemple dans iCloud Drive : supprimer FitApp efface tes données.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                    if lastBackup > 0 {
                        Text("Dernière sauvegarde : \(Date(timeIntervalSince1970: lastBackup).formatted(date: .long, time: .shortened))")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                    PrimaryButton(title: "Exporter la sauvegarde") {
                        export(.json) { try Store.backup(from: context).encoded() }
                    }
                    Stepper(backupEvery == 0 ? "Pas de rappel" : backupEvery == 1 ? "Rappel après chaque séance" : "Rappel toutes les \(backupEvery) séances",
                            value: $backupEvery, in: 0...30)
                    Button("Exporter les séries en CSV") {
                        // La marque d'ordre des octets fait lire les accents aux tableurs.
                        export(.commaSeparatedText) { Data(("\u{FEFF}" + (try Store.performanceCSV(from: context))).utf8) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .card()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Restaurer").font(.headline)
                    Text("Le carnet et les pesées sont ajoutés sans doublon. Les programmes sont remplacés par ceux du fichier.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                    Button("Choisir une sauvegarde") { importing = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.bordered)
                }
                .card()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sur cet iPhone").font(.headline)
                    Text("Des copies sont faites après chaque séance, avant une restauration et avant une correction. Les \(LocalBackups.limit) dernières sont gardées. Elles disparaissent avec l'app et ne remplacent pas un export.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                    NavigationLink {
                        LocalBackupsView { pending = $0 }
                    } label: {
                        Label("Copies locales", systemImage: "clock.arrow.circlepath").frame(minHeight: 44)
                    }
                    NavigationLink {
                        TrashView()
                    } label: {
                        Label("Corbeille", systemImage: "trash").frame(minHeight: 44)
                    }
                }
                .card()
                if let message { Text(message).card() }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Sauvegarde")
        .fileExporter(isPresented: $exporting, document: file, contentType: type,
                      defaultFilename: "FitApp-\(Date.now.formatted(.iso8601.year().month().day()))") { result in
            switch result {
            case .success:
                if type == .json { lastBackup = Date.now.timeIntervalSince1970 }
                message = "Fichier enregistré."
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                pending = try read(result.get())
                message = nil
            } catch {
                message = error.localizedDescription
            }
        }
        .sheet(item: $pending) { backup in
            RestorePreviewView(backup: backup) { restore(backup) }
        }
    }

    private var automaticCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sauvegarde automatique").font(.headline)
            Text("Après chaque séance et en quittant l'app, une copie va dans le dossier de ton choix, par exemple dans iCloud Drive. Un fichier par jour, \(ExternalBackup.limit) gardés, non chiffrés.")
                .font(.subheadline).foregroundStyle(Theme.secondary)
            if let folderName {
                Label("Dossier : \(folderName)", systemImage: "folder")
                if automaticDate > 0 {
                    Text("Dernière copie : \(Date(timeIntervalSince1970: automaticDate).formatted(date: .long, time: .shortened))")
                        .font(.caption).foregroundStyle(Theme.secondary)
                }
                if let automaticError {
                    Label("Copie non faite : \(automaticError) Choisis à nouveau le dossier.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Theme.alert)
                }
            }
            Button(folderName == nil ? "Choisir un dossier" : "Changer de dossier") { choosingFolder = true }
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.bordered)
            if folderName != nil {
                Button("Désactiver", role: .destructive) { ExternalBackup.shared.disable() }
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .card()
        // Attaché à la carte : deux sélecteurs sur la même vue se masquent.
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            do {
                try ExternalBackup.shared.choose(result.get())
                Task { await ExternalBackup.shared.run(context) }
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func export(_ type: UTType, _ make: () throws -> Data) {
        do {
            file = ExportFile(data: try make())
            self.type = type
            exporting = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func read(_ url: URL) throws -> Backup {
        // Un fichier hors de l'app n'est lisible qu'entre ces deux appels.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Backup.decode(Data(contentsOf: url))
    }

    private func restore(_ backup: Backup) {
        pending = nil
        // L'état d'avant reste récupérable dans les copies locales.
        LocalBackups.shared.snapshot(context, reason: "Avant restauration")
        do {
            let added = try Store.restore(backup, into: context)
            HealthService.resetWeightSync()
            restoreCount += 1
            message = "Restauré : \(added.sessions) séance(s) et \(added.weights) pesée(s) ajoutées."
        } catch {
            message = "Rien n'a été modifié. \(error.localizedDescription)"
        }
    }
}
