import SwiftUI

/// Écran « Cadenas » : les codes, masqués tant que Face ID n'a pas été passé.
struct PadlocksView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = PadlocksModel(vault: PadlocksView.vault)
    @State private var adding = false
    @State private var deleting: Padlock?

    private static var vault: any PadlockVault {
        #if DEBUG
        // Les tests d'interface ne peuvent pas passer Face ID et ne touchent pas au Trousseau.
        if ProcessInfo.processInfo.arguments.contains("-uitest") { return MemoryPadlockVault() }
        #endif
        return KeychainPadlockVault()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !model.isAvailable {
                    Label(PadlockError.noPasscode.localizedDescription, systemImage: "lock.slash")
                        .foregroundStyle(Theme.alert)
                        .card()
                }
                if let message = model.message { Text(message).foregroundStyle(Theme.alert).card() }
                if model.padlocks.isEmpty {
                    ContentUnavailableView("Aucun cadenas", systemImage: "lock",
                        description: Text("Ajoute un cadenas pour retrouver son code."))
                }
                ForEach(model.padlocks) { row($0) }
                if model.isAvailable {
                    PrimaryButton(title: "Ajouter un cadenas") {
                        model.mask()
                        model.message = nil
                        adding = true
                    }
                }
                Text("Les codes restent sur cet iPhone : ils ne sont pas dans les sauvegardes de FitApp. Retirer le code de l'iPhone les efface.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("Cadenas")
        .onAppear { model.load() }
        .onDisappear { model.lock() }
        // Masqué dès « inactif », avant l'image gardée par le sélecteur d'apps.
        .onChange(of: scenePhase) { _, phase in
            if phase == .inactive { model.mask() }
            if phase == .background { model.lock() }
            if phase == .active { model.load() }
        }
        .sheet(isPresented: $adding) {
            PadlockForm(title: "Nouveau cadenas", model: model) { model.add(name: $0, code: $1, note: $2) }
        }
        .sheet(item: $model.editing) { editing in
            PadlockForm(title: "Modifier", model: model, name: editing.padlock.name,
                        code: editing.code, note: editing.padlock.note) {
                await model.save(editing, name: $0, code: $1, note: $2)
            }
        }
        .confirmationDialog("Supprimer « \(deleting?.name ?? "") » ?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { padlock in
            Button("Supprimer", role: .destructive) { model.delete(padlock) }
        } message: { _ in
            Text("Le code sera effacé définitivement.")
        }
    }

    private func row(_ padlock: Padlock) -> some View {
        let code = model.revealed?.id == padlock.id ? model.revealed?.code : nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(padlock.name).font(.headline)
                Spacer()
                Menu {
                    Button("Modifier", systemImage: "pencil") { Task { await model.edit(padlock) } }
                    Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = padlock }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options de \(padlock.name)")
            }
            if !padlock.note.isEmpty {
                Text(padlock.note).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            // Toujours quatre points : la longueur du code ne se devine pas.
            Text(code ?? "••••")
                .font(.title.bold().monospaced())
                .foregroundStyle(Theme.accent)
                .privacySensitive()
                .accessibilityLabel(code ?? "Code masqué")
            Button {
                Task { await model.toggle(padlock.id) }
            } label: {
                Label(code == nil ? "Voir le code" : "Masquer", systemImage: code == nil ? "faceid" : "eye.slash")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .card()
    }
}

private struct PadlockForm: View {
    let title: String
    let model: PadlocksModel
    @State var name = ""
    @State var code = ""
    @State var note = ""
    let save: (String, String, String) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var shown = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Cadenas") {
                    TextField("Nom", text: $name)
                    HStack {
                        // Pas de SecureField : iOS proposerait d'enregistrer le code dans Mots de passe
                        // (et iCloud), hors de la protection de l'app. Les points sont dessinés par-dessus.
                        TextField("Code", text: $code)
                            .foregroundStyle(shown ? Theme.text : .clear)
                            .overlay(alignment: .leading) {
                                if !shown {
                                    Text(String(repeating: "•", count: code.count))
                                        .lineLimit(1)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(shown ? "Masquer le code" : "Afficher le code",
                               systemImage: shown ? "eye.slash" : "eye") { shown.toggle() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                    TextField("Note (facultative)", text: $note, axis: .vertical)
                }
                if let message = model.message {
                    Text(message).foregroundStyle(Theme.alert)
                }
            }
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        Task { if await save(name, code, note) { dismiss() } }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                              || code.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { shown = false }
        }
        .onDisappear { model.message = nil }
    }
}
