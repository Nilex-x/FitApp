import AppIntents

// Les LiveActivityIntent s'exécutent dans le processus de l'app, même app fermée.

struct AddRestTimeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ajouter 15 secondes"
    func perform() async throws -> some IntentResult {
        await RestController.shared.adjust(by: 15)
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Passer le repos"
    func perform() async throws -> some IntentResult {
        await RestController.shared.stop()
        return .result()
    }
}
