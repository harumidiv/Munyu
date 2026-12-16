import XCTest

final class MunyuUITests: XCTestCase {
    @MainActor
    func testClimbAndResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // The app opens on the island unless the stairs were played last.
        app.launchArguments = ["-playStairs", "YES"]
        app.launch()
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        XCTAssertTrue(app.buttons["おまかせ"].waitForExistence(timeout: 10))
        app.buttons["おまかせ"].tap()
        if !app.staticTexts["0 段"].exists {
            center.tap()
            XCTAssertTrue(app.staticTexts["0 段"].waitForExistence(timeout: 6))
        }
        for (offset, seconds) in [0.8, 0.38, 0.70].enumerated() {
            center.press(forDuration: seconds)
            XCTAssertTrue(app.staticTexts["\(offset + 1) 段"].waitForExistence(timeout: 6))
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["3 段"].waitForExistence(timeout: 10))
        center.tap()
        XCTAssertTrue(app.staticTexts["0 段"].waitForExistence(timeout: 6))
        center.press(forDuration: 0.8)
        XCTAssertTrue(app.staticTexts["1 段"].waitForExistence(timeout: 6))
        center.press(forDuration: 1.1)
        XCTAssertTrue(app.staticTexts["0 段"].waitForExistence(timeout: 6))
    }
}
