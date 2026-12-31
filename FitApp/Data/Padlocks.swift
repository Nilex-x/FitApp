import Foundation
import LocalAuthentication
import Observation
import Security

/// La fiche d'un cadenas. Le code n'en fait pas partie : il reste dans le Trousseau.
struct Padlock: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var note = ""
}

enum PadlockError: LocalizedError, Equatable {
    case noPasscode, cancelled, authFailed, codeMissing
    case keychain(OSStatus)

    init(status: OSStatus) {
        switch status {
        case errSecUserCanceled: self = .cancelled
        case errSecAuthFailed, errSecInteractionNotAllowed: self = .authFailed
        case errSecItemNotFound: self = .codeMissing
        default: self = .keychain(status)
        }
    }

    var errorDescription: String? {
        switch self {
        case .noPasscode: "Active un code sur l'iPhone (Réglages > Face ID et code) pour enregistrer des cadenas."
        case .cancelled: "Authentification annulée."
        case .authFailed: "Authentification refusée. Réessaie."
        case .codeMissing: "Ce code n'est plus dans le Trousseau. Supprime le cadenas et ajoute-le à nouveau."
        case .keychain(let status): "Le Trousseau a refusé l'opération (erreur \(status))."
        }
    }
}

/// Le rangement des cadenas, remplaçable dans les tests pour se passer de Face ID.
protocol PadlockVault: Sendable {
    var isAvailable: Bool { get }
    func padlocks() throws -> [Padlock]
    func add(_ padlock: Padlock, code: String) throws
    /// Demande Face ID ou le code de l'iPhone.
    @MainActor func code(of id: UUID, using context: LAContext) async throws -> String
    /// `context` est celui qui vient de lire le code.
    @MainActor func update(_ padlock: Padlock, code: String, using context: LAContext) async throws
    func delete(_ id: UUID) throws
}

/// Deux éléments du Trousseau par cadenas, qui restent sur cet iPhone et disparaissent avec son code :
/// la fiche, lisible app ouverte, et le code, qu'iOS ne rend qu'après Face ID.
struct KeychainPadlockVault: PadlockVault {
    var service = "com.nilexx.fitapp.cadenas"
    private var sheets: String { service + ".fiche" }
    private var codes: String { service + ".code" }

    var isAvailable: Bool {
        var error: NSError?
        if LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) { return true }
        return error?.code != LAError.Code.passcodeNotSet.rawValue
    }

    func padlocks() throws -> [Padlock] {
        var query = item(sheets)
        query[kSecMatchLimit] = kSecMatchLimitAll
        query[kSecReturnAttributes] = true
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try check(status)
        return (result as? [[String: Any]] ?? []).compactMap {
            ($0[kSecValueData as String] as? Data).flatMap { try? JSONDecoder().decode(Padlock.self, from: $0) }
        }
    }

    func add(_ padlock: Padlock, code: String) throws {
        guard isAvailable else { throw PadlockError.noPasscode }
        try check(SecItemAdd(try codeAttributes(padlock.id, code: code) as CFDictionary, nil))
        var sheet = item(sheets, padlock.id)
        sheet[kSecAttrAccessible] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        sheet[kSecValueData] = try JSONEncoder().encode(padlock)
        let status = SecItemAdd(sheet as CFDictionary, nil)
        // Pas de code orphelin : sans fiche, il serait invisible.
        if status != errSecSuccess { SecItemDelete(item(codes, padlock.id) as CFDictionary) }
        try check(status)
    }

    /// Sans contrôle d'accès, pas d'élément : il n'y a pas de repli moins protégé.
    func codeAttributes(_ id: UUID, code: String) throws -> [CFString: Any] {
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil)
        else { throw PadlockError.keychain(errSecParam) }
        var attributes = item(codes, id)
        attributes[kSecAttrAccessControl] = access
        attributes[kSecValueData] = Data(code.utf8)
        return attributes
    }

    @MainActor func code(of id: UUID, using context: LAContext) async throws -> String {
        var query = item(codes, id)
        query[kSecReturnData] = true
        query[kSecUseAuthenticationContext] = context
        nonisolated(unsafe) let request = query as CFDictionary
        // L'appel attend Face ID : jamais sur le fil principal.
        return try await Task.detached {
            var result: CFTypeRef?
            let status = SecItemCopyMatching(request, &result)
            guard status == errSecSuccess else { throw PadlockError(status: status) }
            guard let data = result as? Data else { throw PadlockError.codeMissing }
            return String(decoding: data, as: UTF8.self)
        }.value
    }

    @MainActor func update(_ padlock: Padlock, code: String, using context: LAContext) async throws {
        var query = item(codes, padlock.id)
        query[kSecUseAuthenticationContext] = context
        nonisolated(unsafe) let request = query as CFDictionary
        nonisolated(unsafe) let change = [kSecValueData: Data(code.utf8)] as CFDictionary
        // Modifié en place : le contrôle d'accès est gardé et rien n'est perdu en cas d'annulation.
        let status = await Task.detached { SecItemUpdate(request, change) }.value
        guard status == errSecSuccess else { throw PadlockError(status: status) }
        try check(SecItemUpdate(item(sheets, padlock.id) as CFDictionary,
                                [kSecValueData: try JSONEncoder().encode(padlock)] as CFDictionary))
    }

    func delete(_ id: UUID) throws {
        for service in [codes, sheets] {
            let status = SecItemDelete(item(service, id) as CFDictionary)
            if status != errSecItemNotFound { try check(status) }
        }
    }

    private func item(_ service: String, _ id: UUID? = nil) -> [CFString: Any] {
        var item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        if let id { item[kSecAttrAccount] = id.uuidString }
        return item
    }

    private func check(_ status: OSStatus) throws {
        if status != errSecSuccess { throw PadlockError(status: status) }
    }
}

#if DEBUG
/// Pour les tests seulement : en mémoire, sans Face ID. Absent des versions Release.
final class MemoryPadlockVault: PadlockVault, @unchecked Sendable {
    var isAvailable = true
    var failure: PadlockError?
    /// Appelé pendant l'authentification, pour simuler une sortie de l'app.
    var whileAuthenticating: (@MainActor @Sendable () -> Void)?
    private var sheets: [Padlock] = []
    private var codes: [UUID: String] = [:]

    func padlocks() throws -> [Padlock] { sheets }

    func add(_ padlock: Padlock, code: String) throws {
        guard isAvailable else { throw PadlockError.noPasscode }
        if let failure { throw failure }
        sheets.append(padlock)
        codes[padlock.id] = code
    }

    func code(of id: UUID, using context: LAContext) async throws -> String {
        await whileAuthenticating?()
        if let failure { throw failure }
        guard let code = codes[id] else { throw PadlockError.codeMissing }
        return code
    }

    func update(_ padlock: Padlock, code: String, using context: LAContext) async throws {
        if let failure { throw failure }
        guard let index = sheets.firstIndex(where: { $0.id == padlock.id }) else { throw PadlockError.codeMissing }
        sheets[index] = padlock
        codes[padlock.id] = code
    }

    func delete(_ id: UUID) throws {
        if let failure { throw failure }
        sheets.removeAll { $0.id == id }
        codes[id] = nil
    }
}
#endif

/// L'état de l'écran. Un code lu n'y reste que tant que l'app est à l'écran.
@MainActor @Observable
final class PadlocksModel {
    /// Un code ouvert pour modification, avec l'authentification qui l'a permis.
    struct Editing: Identifiable {
        let padlock: Padlock
        let code: String
        let context: LAContext
        var id: UUID { padlock.id }
    }

    private let vault: any PadlockVault
    private(set) var padlocks: [Padlock] = []
    /// Un seul code visible à la fois.
    private(set) var revealed: (id: UUID, code: String)?
    var editing: Editing?
    var message: String?
    private var pending: LAContext?
    /// Change à chaque verrouillage : une réponse arrivée après est jetée.
    private var generation = 0

    init(vault: any PadlockVault) { self.vault = vault }

    var isAvailable: Bool { vault.isAvailable }

    func load() {
        attempt { padlocks = try vault.padlocks().sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }

    func toggle(_ id: UUID) async {
        if revealed?.id == id { return mask() }
        mask()
        if let (code, _) = await authenticate(id, reason: "Afficher le code du cadenas") {
            revealed = (id, code)
        }
    }

    func edit(_ padlock: Padlock) async {
        mask()
        if let (code, context) = await authenticate(padlock.id, reason: "Modifier le code du cadenas") {
            editing = Editing(padlock: padlock, code: code, context: context)
        }
    }

    /// L'app n'est plus active. La demande Face ID passe aussi par là : elle n'est pas annulée.
    func mask() { revealed = nil }

    /// L'app est quittée ou l'écran fermé : tout code en mémoire est oublié.
    func lock() {
        generation += 1
        pending?.invalidate()
        pending = nil
        editing?.context.invalidate()
        editing = nil
        mask()
    }

    func add(name: String, code: String, note: String) -> Bool {
        guard let (padlock, code) = validated(Padlock(name: name, note: note), code) else { return false }
        return attempt {
            try vault.add(padlock, code: code)
            load()
        }
    }

    func save(_ editing: Editing, name: String, code: String, note: String) async -> Bool {
        guard let (padlock, code) = validated(Padlock(id: editing.id, name: name, note: note), code) else { return false }
        do {
            try await vault.update(padlock, code: code, using: editing.context)
            message = nil
            load()
            return true
        } catch {
            report(error)
            return false
        }
    }

    func delete(_ padlock: Padlock) {
        attempt {
            try vault.delete(padlock.id)
            if revealed?.id == padlock.id { mask() }
            load()
        }
    }

    private func validated(_ padlock: Padlock, _ code: String) -> (Padlock, String)? {
        var padlock = padlock
        padlock.name = padlock.name.trimmingCharacters(in: .whitespacesAndNewlines)
        padlock.note = padlock.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !padlock.name.isEmpty, !code.isEmpty else {
            message = "Il faut un nom et un code."
            return nil
        }
        return (padlock, code)
    }

    private func authenticate(_ id: UUID, reason: String) async -> (String, LAContext)? {
        guard pending == nil else { return nil }
        guard vault.isAvailable else {
            report(PadlockError.noPasscode)
            return nil
        }
        let context = LAContext()
        context.localizedReason = reason
        pending = context
        message = nil
        let started = generation
        defer { if pending === context { pending = nil } }
        do {
            let code = try await vault.code(of: id, using: context)
            return started == generation ? (code, context) : nil
        } catch {
            if started == generation { report(error) }
            return nil
        }
    }

    @discardableResult
    private func attempt(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            message = nil
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Annuler n'est pas une erreur à afficher.
    private func report(_ error: Error) {
        message = error as? PadlockError == .cancelled ? nil : error.localizedDescription
    }
}
