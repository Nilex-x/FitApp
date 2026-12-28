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

struct BackupView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("lastBackup") private var lastBackup = 0.0
    @AppStorage("restoreCount") private var restoreCount = 0
    @State private var file: ExportFile?
    @State private var type = UTType.json
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: Backup?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sauvegarder").font(.headline)
                    Text("Programmes, carnet et pesées. Range le fichier hors de l'app, par exemple dans iCloud Drive : supprimer FitApp efface tes données.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                    if lastBackup > 0 {
                        Text("Dernière sauvegarde : \(Date(timeIntervalSince1970: lastBackup).formatted(date: .long, time: .shortened))")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                    PrimaryButton(title: "Exporter la sauvegarde") {
                        export(.json) { try Store.backup(from: context).encoded() }
                    }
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
        .confirmationDialog(
            pending.map { "Sauvegarde du \($0.createdAt.formatted(date: .long, time: .shortened)) : \($0.sessions.count) séance(s), \($0.weights.count) pesée(s). Tes programmes actuels seront remplacés, ainsi que les notes et réglages de machine présents dans la sauvegarde." } ?? "",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            Button("Restaurer", role: .destructive) { restore() }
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

    private func restore() {
        guard let backup = pending else { return }
        pending = nil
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
