import XCTest

final class SleepRegularityUITests: XCTestCase {
    @MainActor
    func testSRIWindowControlsAndHistorySelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-automation-demo"]
        app.launch()
        let sri = app.buttons["SRI"]
        XCTAssertTrue(sri.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["Core"].exists)
        XCTAssertLessThan(sri.frame.minX, app.buttons["Score"].frame.minX)
        sri.tap()
        XCTAssertFalse(app.staticTexts["Sleep Regularity Index"].exists)
        XCTAssertFalse(app.staticTexts["Estimated from your sleep logs"].exists)
        XCTAssertFalse(app.buttons["About Sleep Regularity Index"].exists)
        XCTAssertFalse(app.staticTexts["Day-to-day"].exists)
        let chart = app.descendants(matching: .any).matching(identifier: "metrics.sri.chart").firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        let windowLabel = app.staticTexts["metrics.sri.window"]
        let sevenDayLabel = windowLabel.label
        app.buttons["14D"].tap()
        XCTAssertNotEqual(windowLabel.label, sevenDayLabel)
        let fourteenDayLabel = windowLabel.label
        app.buttons["28D"].tap()
        XCTAssertNotEqual(windowLabel.label, fourteenDayLabel)
        let twentyEightDayLabel = windowLabel.label
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "sri-28-day-controls"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertNotEqual(windowLabel.label, twentyEightDayLabel)
        app.buttons["Show all chart history"].tap()
        XCTAssertTrue(app.buttons["28D"].isSelected)
        app.buttons["Show past 90 days"].tap()
        XCTAssertEqual(windowLabel.label, twentyEightDayLabel)
        app.buttons["7D"].tap()
        XCTAssertEqual(windowLabel.label, sevenDayLabel)
    }
}
