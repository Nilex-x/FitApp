import Foundation
import LocalAuthentication
import Security
import Testing
@testable import FitApp

@MainActor struct PadlockTests {
    let vault = MemoryPadlockVault()
    let model: PadlocksModel

    init() { model = PadlocksModel(vault: vault) }

    private func addOne() throws -> Padlock {
        #expect(model.add(name: "  Vélo ", code: " 4821 ", note: "Cave"))
        return try #require(model.padlocks.first)
    }

    @Test func ajoutMasqueParDefautPuisAffichageEtMasquage() async throws {
        let padlock = try addOne()
        #expect(padlock.name == "Vélo" && padlock.note == "Cave")
        #expect(model.revealed == nil)
        await model.toggle(padlock.id)
        #expect(model.revealed?.code == "4821")
        await model.toggle(padlock.id)
        #expect(model.revealed == nil)
    }

    @Test func nomEtCodeObligatoires() {
        #expect(!model.add(name: " ", code: "1", note: ""))
        #expect(!model.add(name: "Sac", code: "  ", note: ""))
        #expect(model.padlocks.isEmpty && model.message != nil)
    }

    @Test func annulationSilencieuseEtEchecSignale() async throws {
        let padlock = try addOne()
        vault.failure = .cancelled
        await model.toggle(padlock.id)
        #expect(model.revealed == nil && model.message == nil)
        vault.failure = .authFailed
        await model.toggle(padlock.id)
        #expect(model.revealed == nil && model.message == PadlockError.authFailed.localizedDescription)
        await model.edit(padlock)
        #expect(model.editing == nil)
    }

    @Test func sansCodeDeLIPhoneRienNEstEnregistre() {
        vault.isAvailable = false
        #expect(!model.add(name: "Sac", code: "1234", note: ""))
        #expect(model.padlocks.isEmpty)
        #expect(model.message == PadlockError.noPasscode.localizedDescription)
    }

    @Test func quitterLAppMasqueEtFermeLaModification() async throws {
        let padlock = try addOne()
        await model.toggle(padlock.id)
        model.mask()
        #expect(model.revealed == nil)
        await model.edit(padlock)
        #expect(model.editing?.code == "4821")
        model.lock()
        #expect(model.editing == nil && model.revealed == nil)
    }

    /// Face ID rend l'app inactive : le code demandé s'affiche quand même, mais pas si l'app a été quittée.
    @Test func reponsePendantInactifOuApresSortie() async throws {
        let padlock = try addOne()
        let model = model
        vault.whileAuthenticating = { model.mask() }
        await model.toggle(padlock.id)
        #expect(model.revealed?.code == "4821")
        model.mask()
        vault.whileAuthenticating = { model.lock() }
        await model.toggle(padlock.id)
        #expect(model.revealed == nil)
        await model.edit(padlock)
        #expect(model.editing == nil)
    }

    @Test func modificationEtSuppression() async throws {
        let padlock = try addOne()
        await model.edit(padlock)
        let editing = try #require(model.editing)
        #expect(await model.save(editing, name: "Casier", code: "0007", note: ""))
        #expect(model.padlocks.map(\.name) == ["Casier"])
        await model.toggle(padlock.id)
        #expect(model.revealed?.code == "0007")
        model.delete(padlock)
        #expect(model.padlocks.isEmpty && model.revealed == nil)
    }

    @Test func leCodeEstProtegeParLeTrousseau() throws {
        let attributes = try KeychainPadlockVault().codeAttributes(UUID(), code: "1234")
        #expect(attributes[kSecAttrAccessControl] != nil)
        // L'accessibilité est portée par le contrôle d'accès, jamais posée à part.
        #expect(attributes[kSecAttrAccessible] == nil)
    }

    #if targetEnvironment(simulator)
    /// Le vrai Trousseau, sur simulateur seulement : il n'y applique pas le contrôle d'accès, donc ce test
    /// vérifie les requêtes, pas la protection. Sur un iPhone, il attendrait Face ID.
    @Test func allerRetourDansLeTrousseau() async throws {
        let vault = KeychainPadlockVault(service: "test.cadenas.\(UUID().uuidString)")
        var padlock = Padlock(name: "Essai")
        try vault.add(padlock, code: "1234")
        defer { try? vault.delete(padlock.id) }
        #expect(try vault.padlocks() == [padlock])
        let context = LAContext()
        #expect(try await vault.code(of: padlock.id, using: context) == "1234")
        padlock.note = "Cave"
        try await vault.update(padlock, code: "5678", using: context)
        #expect(try vault.padlocks() == [padlock])
        #expect(try await vault.code(of: padlock.id, using: context) == "5678")
        try vault.delete(padlock.id)
        #expect(try vault.padlocks().isEmpty)
        await #expect(throws: PadlockError.codeMissing) { try await vault.code(of: padlock.id, using: LAContext()) }
    }
    #endif
}
