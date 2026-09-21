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
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "sri-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
        let chart = app.descendants(matching: .any).matching(identifier: "metrics.sri.chart").firstMatch
        XCTAssertTrue(chart.exists, "SRI should show a historical chart")
        XCTAssertTrue(app.staticTexts["7-day rolling SRI"].exists)
        if chart.exists {
            let window = app.staticTexts["metrics.sri.window"]
            let latestWindow = window.label
            chart.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
            XCTAssertNotEqual(window.label, latestWindow, "Selecting history should update the seven-day date range")
            let selectedScreenshot = XCTAttachment(screenshot: app.screenshot())
            selectedScreenshot.name = "sri-selected-week"
            selectedScreenshot.lifetime = .keepAlways
            add(selectedScreenshot)
            app.buttons["All"].tap()
            app.buttons["90D"].tap()
            XCTAssertEqual(window.label, latestWindow, "Changing range should return selection to the latest window")
        }
        app.buttons["About Sleep Regularity Index"].tap()
        XCTAssertTrue(app.staticTexts["Sleep Regularity Index (SRI)"].waitForExistence(timeout: 5))
    }
}
