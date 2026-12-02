import XCTest

/// Options a household adds to a routine's logs, on the phone
/// (docs/design/companion-care.md, "Options"): the care sheet's row of things to tick, the
/// household's own beside Pee and Poo. Runs only on an iPhone simulator.
@MainActor
final class PhoneCareOptionsTests: XCTestCase, PhoneTestHelpers {
    override func setUpWithError() throws {
        continueAfterFailure = false
        let isPad = MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .pad }
        try XCTSkipIf(isPad, "The phone tests run on an iPhone")
    }

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.porchlight()
        app.launchArguments = ["-sampleHousehold", "-sampleCareOption", "YES", "-debugCompanionNow", UITestClock.at(17, 20), "-me", "James"] + arguments
        app.launch()
        return app
    }

    func testTickingAnOptionOnAWalk() {
        let app = launch()
        let more = app.buttons["More details for Yo-Yo's walk"]
        XCTAssertTrue(more.waitForExistence(timeout: 60))
        more.tap()
        XCTAssertTrue(app.staticTexts["Log a walk"].waitForExistence(timeout: 5), "More… opens the care sheet")
        let pee = app.buttons["💧 Pee"], limping = app.buttons["🩹 Limping"], nothing = app.buttons["🤷 Nothing"]
        XCTAssertTrue(limping.waitForExistence(timeout: 5), "The household's own option is in the row")
        XCTAssertTrue(pee.isSelected, "Pee starts ticked, as it always has")
        XCTAssertFalse(limping.isSelected)
        limping.tap()
        XCTAssertTrue(limping.isSelected)
        nothing.tap()
        XCTAssertTrue(nothing.isSelected && !pee.isSelected && !limping.isSelected, "Nothing clears them all")
        limping.tap()
        snapshot("phone-care-options-10-sheet")
        app.buttons["save-care"].waitToSettle()
        app.buttons["save-care"].tap()
        XCTAssertTrue(app.staticTexts["Walk logged"].waitForExistence(timeout: 5))
    }
}
