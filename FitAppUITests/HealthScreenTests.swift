import XCTest

final class HealthScreenTests: XCTestCase {
    @MainActor
    func testEcranSanteSansDemandeAutomatique() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        app.buttons["Santé et montre"].tap()
        XCTAssertTrue(app.staticTexts["Cœur en direct (Bluetooth)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Connecter Apple Santé"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "15-sante"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
