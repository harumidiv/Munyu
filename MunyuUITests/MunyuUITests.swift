import XCTest

final class MunyuUITests: XCTestCase {
    @MainActor
    func testClimbAndResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-noLaunchAd", "YES"]
        // The app opens on the save files.
        func openStairs() {
            app.launch()
            XCTAssertTrue(app.buttons["階段で遊ぶ"].waitForExistence(timeout: 10))
            app.buttons["階段で遊ぶ"].tap()
        }
        openStairs()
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
        openStairs()
        XCTAssertTrue(app.staticTexts["3 段"].waitForExistence(timeout: 10))
        center.tap()
        XCTAssertTrue(app.staticTexts["0 段"].waitForExistence(timeout: 6))
        center.press(forDuration: 0.8)
        XCTAssertTrue(app.staticTexts["1 段"].waitForExistence(timeout: 6))
        center.press(forDuration: 1.1)
        XCTAssertTrue(app.staticTexts["0 段"].waitForExistence(timeout: 6))
    }

    @MainActor
    func testStartLeaveAndEraseASaveFile() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-noLaunchAd", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["save1"].waitForExistence(timeout: 10))
        // Only an unused file is touched, as this one is erased at the end.
        let free = (1...3).first { !app.buttons["データ\($0)を消す"].exists }
        let number = try XCTUnwrap(free, "空のデータがない")
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 6) { alert.buttons.firstMatch.tap() }
        shoot("select")
        app.buttons["save\(number)"].tap()
        XCTAssertTrue(app.buttons["スキップ"].waitForExistence(timeout: 20))
        app.buttons["スキップ"].tap()
        XCTAssertTrue(app.buttons["メニュー"].waitForExistence(timeout: 10))
        app.buttons["メニュー"].tap()
        let back = app.buttons["セーブデータを選ぶ"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        shoot("menu")
        back.tap()
        let erase = app.buttons["データ\(number)を消す"]
        XCTAssertTrue(erase.waitForExistence(timeout: 10))
        shoot("used")
        erase.tap()
        shoot("alert")
        app.alerts.buttons["消す"].tap()
        XCTAssertTrue(erase.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["save\(number)"].exists)
    }

    @MainActor
    private func shoot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
