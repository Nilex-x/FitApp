import XCTest

final class ProgressTests: XCTestCase {
    @MainActor
    func testBibliothequeEtProgres() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()

        app.tabBars.buttons["Programmes"].tap()
        app.navigationBars.buttons["Exercices"].tap()
        XCTAssertTrue(app.staticTexts["Mes exercices"].waitForExistence(timeout: 10))
        snapshot(app, "10-bibliotheque")
        app.staticTexts["Développé couché barre"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Consignes"].waitForExistence(timeout: 5))
        snapshot(app, "11-fiche")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("zzzzzzzz")
        let reset = app.buttons["Réinitialiser la recherche"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reset.tap()
        XCTAssertTrue(app.staticTexts["Mes exercices"].waitForExistence(timeout: 5))
        search.tap()
        search.typeText("face pull")
        app.staticTexts["Face Pull"].firstMatch.tap()
        app.buttons["Ajouter à un programme"].tap()
        app.buttons["Pull"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Ajouté à Pull"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        app.tabBars.buttons["Progrès"].tap()
        XCTAssertTrue(app.staticTexts["Semaine en cours"].waitForExistence(timeout: 5))
        snapshot(app, "12-volume")
        app.buttons["Poids"].tap()
        let field = app.textFields["Poids en kg"]
        field.tap()
        field.typeText("72,5")
        app.buttons["Ajouter la pesée"].tap()
        XCTAssertTrue(app.staticTexts["72,5 kg"].waitForExistence(timeout: 5))
        snapshot(app, "13-poids")
    }

    @MainActor
    func testRecordsApresUneSeance() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        let menu = app.buttons["Faire une autre séance"]
        for _ in 0..<5 where !menu.isHittable { app.swipeUp() }
        menu.tap()
        app.buttons["Push"].firstMatch.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Autoriser", "Allow"] where springboard.buttons[label].waitForExistence(timeout: 1) {
            springboard.buttons[label].tap()
        }
        app.buttons["Liste"].tap()
        app.buttons["Plus lourd"].firstMatch.tap()
        app.buttons["Valider la série 1"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
        let finish = app.buttons["Terminer la séance"]
        for _ in 0..<12 where !finish.isHittable { app.swipeUp(velocity: .fast) }
        finish.tap()
        app.buttons["Enregistrer"].tap()

        app.tabBars.buttons["Progrès"].tap()
        app.segmentedControls.buttons["Exercices"].tap()
        let row = app.staticTexts["Développé couché barre"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Charge max"].waitForExistence(timeout: 5))
        app.swipeUp()
        snapshot(app, "14-records")
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
