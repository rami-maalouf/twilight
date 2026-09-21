import XCTest

final class SleepRegularityUITests: XCTestCase {
    @MainActor
    func testSRIReplacesCoreBeforeScoreAndExplainsEstimate() {
        let app = XCUIApplication()
        app.launchArguments = ["-automation-demo"]
        app.launch()
        let sri = app.buttons["SRI"]
        XCTAssertTrue(sri.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["Core"].exists)
        XCTAssertLessThan(sri.frame.minX, app.buttons["Score"].frame.minX)
        sri.tap()
        XCTAssertTrue(app.staticTexts["Sleep Regularity Index"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Estimated from your sleep logs"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "sri-dashboard"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["About Sleep Regularity Index"].tap()
        XCTAssertTrue(app.staticTexts["Sleep Regularity Index (SRI)"].waitForExistence(timeout: 5))
    }
}
