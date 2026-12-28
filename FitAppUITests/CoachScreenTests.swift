import XCTest

final class CoachScreenTests: XCTestCase {
    /// L'écran s'ouvre, que le modèle soit disponible ou non.
    @MainActor
    func testOngletCoach() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.tabBars.buttons["Coach"].tap()
        let ready = app.buttons["Résumer ma semaine"]
        XCTAssertTrue(ready.waitForExistence(timeout: 3) || app.staticTexts["Coach indisponible"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "16-coach"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
