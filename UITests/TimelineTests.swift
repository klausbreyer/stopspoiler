import XCTest

final class TimelineTests: XCTestCase {
    func testFormulaOneListAndSportSelection() throws {
        #if targetEnvironment(simulator)
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let selection = app.switches["sport-f1"].switches.firstMatch
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        if selection.value as? String == "1" {
            selection.tap()
            app.alerts.buttons["Ausschalten"].tap()
        }
        selection.tap()
        XCTAssertEqual(selection.value as? String, "1")
        app.buttons["Sperrliste und Termine"].tap()
        XCTAssertTrue(app.staticTexts["sky.de"].exists)
        XCTAssertTrue(app.staticTexts["the-race.com"].exists)
        #else
        throw XCTSkip("This test uses the simulator authorization adapter.")
        #endif
    }

    func testTimedLockPersistsAndNextSessionRearmsAfterRelease() throws {
        let app = XCUIApplication()
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "test", withExtension: "json"))
        app.launchEnvironment["STOPSPOILER_TEST_CATALOG"] = try Data(contentsOf: fixture).base64EncodedString()
        app.launchEnvironment["STOPSPOILER_TEST_NOW"] = "2030-06-15T13:59:45Z"
        app.launchEnvironment["STOPSPOILER_TEST_RESET"] = "1"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        app.switches["sport-test"].switches.firstMatch.tap()
        let quali = app.buttons["release-test-quali"]
        XCTAssertFalse(quali.exists)
        XCTAssertTrue(quali.waitForExistence(timeout: 22))
        app.terminate()
        app.launchEnvironment["STOPSPOILER_TEST_RESET"] = "0"
        app.launchEnvironment["STOPSPOILER_TEST_NOW"] = "2030-06-15T14:01:35Z"
        app.launch()
        XCTAssertTrue(quali.waitForExistence(timeout: 5))
        quali.tap()
        app.alerts.buttons["Abbrechen"].tap()
        XCTAssertTrue(quali.exists)
        quali.tap()
        app.alerts.buttons["Jetzt freigeben"].tap()
        XCTAssertFalse(quali.exists)
        let race = app.buttons["release-test-race"]
        XCTAssertTrue(race.waitForExistence(timeout: 30))
        race.tap()
        app.alerts.buttons["Jetzt freigeben"].tap()
        XCTAssertFalse(race.exists)
        app.buttons["Sperrliste und Termine"].tap()
        XCTAssertTrue(app.staticTexts["example.org"].exists)
    }
}
