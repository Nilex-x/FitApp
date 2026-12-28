import XCTest

final class CoachScreenTests: XCTestCase {
    /// L'écran s'ouvre, que le modèle soit disponible ou non.
    @MainActor
    func testOngletCoach() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.tabBars.buttons["Coach"].tap()
        // Les fonctions calculées sont là avec ou sans modèle.
        XCTAssertTrue(app.buttons["Mes derniers records"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Voir le bilan"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "16-coach"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
