import Observation
import SwiftData
import SwiftUI

/// Signale à l'écran un enregistrement qui a échoué. Les changements restent en mémoire :
/// « Réessayer » les enregistre.
@MainActor @Observable
final class SaveErrors {
    static let shared = SaveErrors()
    var message: String?
}

extension ModelContext {
    /// Enregistre et prévient en cas d'échec, au lieu de l'ignorer.
    @MainActor @discardableResult
    func saveReporting() -> Bool {
        do {
            try save()
            return true
        } catch {
            SaveErrors.shared.message = error.localizedDescription
            return false
        }
    }
}

extension View {
    /// À poser sur chaque écran racine : une alerte ne traverse pas une présentation plein écran.
    func saveErrorAlert() -> some View { modifier(SaveErrorAlert()) }
}

private struct SaveErrorAlert: ViewModifier {
    @Environment(\.modelContext) private var context
    @State private var errors = SaveErrors.shared

    func body(content: Content) -> some View {
        content.alert(
            "Enregistrement impossible",
            isPresented: Binding(get: { errors.message != nil }, set: { if !$0 { errors.message = nil } })
        ) {
            Button("Réessayer") {
                // Au tour suivant, pour que l'alerte puisse reparaître si ça échoue encore.
                Task { context.saveReporting() }
            }
            Button("Plus tard", role: .cancel) {}
        } message: {
            Text(errors.message ?? "")
        }
    }
}
