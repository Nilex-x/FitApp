import Foundation
import SwiftData
import Testing
@testable import FitApp

@MainActor @Suite(.serialized) struct ExternalBackupTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString
    let defaults: UserDefaults
    var external: ExternalBackup { ExternalBackup(defaults: defaults) }

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        try Store.seedIfNeeded(container.mainContext)
        defaults = try #require(UserDefaults(suiteName: suite))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func weigh() throws {
        context.insert(BodyWeight(date: .now, kg: 70, source: "manual"))
        try context.save()
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func unFichierParJourRelisible() async throws {
        try weigh()
        try external.choose(folder)
        await external.run(context, now: Date(timeIntervalSince1970: 100_000), timeZone: .gmt)
        await external.run(context, now: Date(timeIntervalSince1970: 100_060), timeZone: .gmt)
        let name = try #require(try files().first)
        #expect(try files().count == 1 && name.hasSuffix("1970-01-02.json"))
        #expect(try Backup.decode(Data(contentsOf: folder.appending(path: name))).weights.map(\.kg) == [70])
        #expect(defaults.double(forKey: ExternalBackup.dateKey) == 100_060)
        #expect(defaults.double(forKey: "lastBackup") == 100_060)
    }

    @Test func leFichierPorteLeJourLocal() async throws {
        try weigh()
        try external.choose(folder)
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        // 23 h 30 UTC le 1er janvier : il est déjà 0 h 30 le 2 à Paris.
        await external.run(context, now: Date(timeIntervalSince1970: 84_600), timeZone: paris)
        #expect(try files().first?.hasSuffix("1970-01-02.json") == true)
    }

    @Test func leMenageNeToucheQuASesFichiers() async throws {
        try weigh()
        try external.choose(folder)
        let others = ["FitApp-2026-01-01.json", "FitApp-auto-AUTRE1-1969-01-01.json"]
        for name in others { try Data().write(to: folder.appending(path: name)) }
        for day in 0..<(ExternalBackup.limit + 2) {
            await external.run(context, now: Date(timeIntervalSince1970: Double(day) * 86_400 + 3600), timeZone: .gmt)
        }
        let all = try files()
        #expect(all.count == ExternalBackup.limit + others.count)
        #expect(others.allSatisfy(all.contains))
        #expect(!all.contains { $0.hasSuffix("1970-01-02.json") })
    }

    @Test func uneBaseVideNEcritRien() async throws {
        try external.choose(folder)
        await external.run(context)
        #expect(try files().isEmpty)
    }

    @Test func unDossierDisparuSeSignale() async throws {
        try weigh()
        try external.choose(folder)
        try FileManager.default.removeItem(at: folder)
        await external.run(context)
        #expect(defaults.string(forKey: ExternalBackup.errorKey) != nil)
        #expect(defaults.double(forKey: ExternalBackup.dateKey) == 0)
    }
}
