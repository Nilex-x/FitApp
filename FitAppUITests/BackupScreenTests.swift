import XCTest

final class BackupScreenTests: XCTestCase {
    @MainActor
    func testExportOuvreLeSelecteurDeFichiers() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.buttons["Sauvegarde"].tap()
        let export = app.buttons["Exporter la sauvegarde"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Choisir un dossier"].exists)
        add(screenshot(app, "ecran"))
        export.tap()
        // Le sélecteur d'iOS propose d'enregistrer ou de déplacer le fichier.
        let save = app.buttons.matching(NSPredicate(format: "label IN {'Enregistrer', 'Save', 'Déplacer', 'Move'}")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), app.debugDescription)
        add(screenshot(app, "selecteur"))
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) -> XCTAttachment {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }
}
