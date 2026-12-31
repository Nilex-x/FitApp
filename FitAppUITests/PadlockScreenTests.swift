import XCTest

final class PadlockScreenTests: XCTestCase {
    @MainActor
    func testAjoutMasqueAffichageEtSortieDeLApp() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.buttons["Cadenas"].tap()
        let add = app.buttons["Ajouter un cadenas"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        app.textFields["Nom"].tap()
        app.textFields["Nom"].typeText("Casier")
        app.textFields["Code"].tap()
        app.textFields["Code"].typeText("4821")
        self.add(screenshot(app, "saisie"))
        app.buttons["Enregistrer"].tap()
        let show = app.buttons["Voir le code"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["4821"].exists)
        // iOS ne doit pas proposer d'enregistrer le code dans Mots de passe.
        let prompt = NSPredicate(format: "label IN {'Not Now', 'Plus tard', 'Pas maintenant'}")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(app.buttons.matching(prompt).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(springboard.buttons.matching(prompt).firstMatch.exists)
        self.add(screenshot(app, "masque"))
        show.tap()
        XCTAssertTrue(app.staticTexts["4821"].waitForExistence(timeout: 5))
        self.add(screenshot(app, "affiche"))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["4821"].exists)
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) -> XCTAttachment {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }
}
