import SwiftData
import SwiftUI

struct HealthWriteRow: View {
    let entry: HealthSync.Entry
    @State private var health = HealthSync.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(entry.name) · \(entry.start.formatted(date: .abbreviated, time: .shortened))")
            if health.isSending(entry) {
                Label("Envoi vers Santé…", systemImage: "arrow.triangle.2.circlepath").font(.caption)
            } else if entry.state == .written {
                Label("Enregistrée dans Santé", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(Theme.accent)
            } else {
                Label(entry.message ?? "Envoi interrompu", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(Theme.alert)
                Button("Réessayer") { Task { await health.retry(entry) } }.frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ce que la restauration ajoutera et remplacera, avant de la lancer.
struct RestorePreviewView: View {
    let backup: Backup
    let confirm: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var preview: RestorePreview?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let preview {
                    Section("Ajouté") {
                        LabeledContent("Séances", value: "\(preview.newSessions)")
                        LabeledContent("Pesées", value: "\(preview.newWeights)")
                        LabeledContent("Exercices", value: "\(preview.newExercises)")
                        LabeledContent("Aliments mangés", value: "\(preview.newMeals)")
                    }
                    Section("Déjà là, gardé tel quel") {
                        LabeledContent("Séances", value: "\(preview.knownSessions)")
                        LabeledContent("Pesées", value: "\(preview.knownWeights)")
                    }
                    Section("Remplacé par le fichier") {
                        LabeledContent("Programmes actuels", value: preview.currentPrograms.joined(separator: ", "))
                        LabeledContent("Programmes du fichier", value: preview.filePrograms.joined(separator: ", "))
                        LabeledContent("Séances types", value: "\(preview.currentTemplates) → \(preview.fileTemplates)")
                        Text("Aussi : les réglages de \(preview.updatedExercises) exercice(s), et les objectifs, le planning, le matériel, les préférences, le profil nutrition et les aliments présents dans le fichier.")
                            .font(.caption)
                    }
                }
                if let error { Text(error).foregroundStyle(Theme.alert) }
            }
            .screenBackground()
            .navigationTitle(backup.createdAt.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restaurer", role: .destructive) { confirm() }.disabled(preview == nil)
                }
            }
            .task {
                do { preview = try Store.preview(backup, in: context) }
                catch { self.error = error.localizedDescription }
            }
        }
    }
}

struct LocalBackupsView: View {
    let restore: (Backup) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var copies: [LocalBackups.Copy]?

    var body: some View {
        List {
            if copies?.isEmpty == true { Text("Aucune copie pour l'instant.") }
            ForEach(copies ?? []) { copy in
                Button {
                    dismiss()
                    restore(copy.backup)
                } label: {
                    VStack(alignment: .leading) {
                        Text(copy.backup.createdAt.formatted(date: .long, time: .shortened))
                        Text("\(copy.reason) · \(copy.backup.sessions.count) séance(s) · \(copy.backup.templates.count) séance(s) type(s) · \(copy.backup.weights.count) pesée(s)")
                            .font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
                .foregroundStyle(Theme.text)
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle("Copies locales")
        .task { copies = LocalBackups.shared.copies() }
    }
}

struct TrashView: View {
    @Environment(\.modelContext) private var context
    @State private var entries: [Backup.TrashedSession] = []
    @State private var toDelete: Backup.TrashedSession?
    @State private var message: String?

    var body: some View {
        List {
            Section {
                if entries.isEmpty { Text("La corbeille est vide.") }
                ForEach(entries, id: \.session.startedAt) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(entry.session.name) · \(entry.session.startedAt.formatted(date: .abbreviated, time: .shortened))")
                        Text("Supprimée \(entry.deletedAt.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(Theme.secondary)
                        HStack {
                            Button("Restaurer") { attempt { try Trash.shared.restore(entry, in: context) } }
                            Spacer()
                            Button("Effacer", role: .destructive) { toDelete = entry }
                        }
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                    }
                }
            } footer: {
                Text("Les séances sont effacées après \(Trash.days) jours.")
            }
            .listRowBackground(Theme.card)
            if let message { Text(message).listRowBackground(Theme.card) }
        }
        .screenBackground()
        .navigationTitle("Corbeille")
        .task { attempt {} }
        .confirmationDialog("Effacer cette séance de la corbeille ? Les copies et exports déjà faits la gardent.",
                            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Effacer", role: .destructive) {
                if let entry = toDelete { attempt { try Trash.shared.remove(entry) } }
            }
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do {
            try work()
            entries = try Trash.shared.entries()
        } catch {
            message = error.localizedDescription
        }
    }
}

struct SessionCorrectionView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var sets: [SetCorrection] = []
    @State private var note = ""
    @State private var feeling: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                ForEach(session.ordered.filter { !$0.sets.isEmpty }) { entry in
                    Section(entry.exercise?.name ?? "Exercice") {
                        ForEach(entry.ordered) { set in
                            if let index = sets.firstIndex(where: { $0.id == set.persistentModelID }) {
                                row(set.title, index)
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                Section("Séance") {
                    Picker("Ressenti", selection: $feeling) {
                        Text("Aucun").tag(String?.none)
                        ForEach(["facile", "correct", "dur"], id: \.self) { Text($0.capitalized).tag(String?.some($0)) }
                    }
                    TextField("Note", text: $note, axis: .vertical)
                }
                .listRowBackground(Theme.card)
                if let error { Text(error).foregroundStyle(Theme.alert) }
            }
            .screenBackground()
            .navigationTitle("Corriger")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") { save() } }
            }
            .onAppear {
                guard sets.isEmpty else { return }
                sets = session.exercises.flatMap(\.sets).map {
                    SetCorrection(id: $0.persistentModelID, weight: $0.weight, reps: $0.reps)
                }
                note = session.note ?? ""
                feeling = session.feeling
            }
        }
    }

    private func row(_ title: String, _ index: Int) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title).strikethrough(sets[index].removed)
                Spacer()
                Button(sets[index].removed ? "Garder" : "Retirer") { sets[index].removed.toggle() }
                    .buttonStyle(.borderless)
            }
            if !sets[index].removed {
                HStack {
                    TextField("Charge", value: $sets[index].weight, format: .number)
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("Charge en kg, \(title)")
                    Text("kg ×")
                    TextField("Reps", value: $sets[index].reps, format: .number)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Répétitions, \(title)")
                }
                .textFieldStyle(.roundedBorder)
            }
        }
    }

    private func save() {
        LocalBackups.shared.snapshot(context, reason: "Avant correction")
        do {
            try Store.correct(session, sets: sets, note: note, feeling: feeling, in: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
