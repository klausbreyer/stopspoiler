import XCTest

final class TimelineTests: XCTestCase {
    func testFormulaOneListAndSportSelection() throws {
        #if targetEnvironment(simulator)
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let selection = app.switches["sport-f1"].switches.firstMatch
        for _ in 0..<6 where !selection.exists || !selection.isHittable { app.swipeUp() }
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        if selection.value as? String != "1" {
            selection.tap()
            XCTAssertTrue(app.navigationBars["Schutz einrichten"].waitForExistence(timeout: 4))
            XCTAssertTrue(app.buttons["Apps auswählen (0)"].exists)
            app.buttons["Abbrechen"].tap()
            XCTAssertEqual(selection.value as? String, "0")
        }
        app.buttons["details-f1"].tap()
        XCTAssertTrue(app.staticTexts["sky.de"].exists)
        XCTAssertTrue(app.staticTexts["the-race.com"].exists)
        #else
        throw XCTSkip("This test runs on an isolated simulator.")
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
        app.buttons["Schutz aktivieren"].tap()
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
        waitForRemoval(quali)
        let race = app.buttons["release-test-race"]
        XCTAssertTrue(race.waitForExistence(timeout: 30))
        race.tap()
        app.alerts.buttons["Jetzt freigeben"].tap()
        waitForRemoval(race)
        app.buttons["details-test"].tap()
        XCTAssertTrue(app.staticTexts["example.org"].exists)
    }

    private func waitForRemoval(_ element: XCUIElement) {
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
    }
}
