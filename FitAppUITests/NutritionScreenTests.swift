import XCTest

final class NutritionScreenTests: XCTestCase {
    @MainActor
    func testProfilPuisAjoutDUnAliment() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.tabBars.buttons["Calories"].tap()
        app.buttons["Profil"].tap()

        let weight = app.textFields["Poids (kg)"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        weight.typeText("88")
        let fat = app.textFields["Taux de graisse (%)"]
        fat.tap()
        fat.typeText("20")
        add(screenshot(app, "profil"))
        app.buttons["Enregistrer"].tap()

        // Prise de masse par défaut : 3100 kcal avec ces chiffres.
        XCTAssertTrue(app.staticTexts["Reste 3 100 kcal".replacingOccurrences(of: " 1", with: "\u{202F}1")]
            .waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Ajouter au repas 1"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Riz")
        app.staticTexts["Riz cru"].tap()
        app.alerts.buttons["Ajouter"].tap()
        XCTAssertTrue(app.staticTexts["354 kcal"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        add(screenshot(app, "journal"))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Ajouter à la collation"].waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) -> XCTAttachment {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }
}
