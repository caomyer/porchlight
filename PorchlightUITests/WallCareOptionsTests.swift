import XCTest

/// Options a household adds to a routine's logs, on the wall
/// (docs/design/companion-care.md, "Options"): added in the routine's editor as an emoji and
/// a name, and ticked on a log beside Pee and Poo.
@MainActor
final class WallCareOptionsTests: XCTestCase, PhoneTestHelpers {
    override func setUp() {
        continueAfterFailure = false
    }

    private func option(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "option-\(name)").firstMatch
    }

    /// The walk's editor lists Pee and Poo as its options. Adding one opens two fields in
    /// place of the button, which stay above the keyboard; taking one off is its ✕.
    func testAddingAndRemovingAnOptionInTheRoutineEditor() {
        let app = XCUIApplication.porchlight()
        app.launchArguments = ["-sampleHousehold", "-startScreen", "settings", "-settingsTopic", "companions", "-debugCompanionSheet", "routine"]
        app.launch()

        let add = app.buttons["add-option"]
        XCTAssertTrue(add.waitForExistence(timeout: 30), "The routine editor offers Add your own")
        XCTAssertTrue(option(app, "Pee").exists && option(app, "Poo").exists, "A walk starts with Pee and Poo")
        XCTAssertFalse(app.buttons["💧 pee"].exists, "and they are no longer pills among the log details")
        snapshot("care-options-10-editor")

        add.tap()
        let emoji = app.textFields["option-emoji"], name = app.textFields["option-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        // A name the routine already has is refused, in words, however it is typed. Done
        // first, while only letters have been typed (see below).
        type("pee", into: name, in: app)
        app.buttons["option-add"].tap()
        XCTAssertEqual(app.staticTexts["option-error"].label, "This routine already has Pee.")
        // The name first, key by key and checked, then the emoji: on a hosted Mac, letters
        // typed after an emoji never arrived (run 46851306778), the keyboard having changed.
        type("Limping", into: name, in: app)
        emoji.tap()
        emoji.typeText("🩹")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertLessThan(app.buttons["option-add"].frame.maxY, keyboard.frame.minY, "Add stays above the keyboard")
        snapshot("care-options-11-typing")
        app.buttons["option-add"].tap()
        XCTAssertTrue(option(app, "Limping").waitForExistence(timeout: 5), "The new option joins the list")
        XCTAssertTrue(app.staticTexts["🩹 Limping"].exists)

        app.buttons["Remove Pee"].tap()
        XCTAssertTrue(option(app, "Pee").waitForNonExistence(timeout: 5), "The ✕ takes an option off")
        XCTAssertTrue(option(app, "Poo").exists)
        snapshot("care-options-12-removed")
    }

    /// The log sheet shows the walk's options in one row under "What happened", the
    /// household's own beside Pee and Poo, and the saved walk says what was ticked.
    func testTickingAnOptionOnAWalk() {
        let app = XCUIApplication.porchlight()
        app.launchArguments = ["-sampleHousehold", "-sampleCareOption", "YES", "-startScreen", "today", "-debugCompanionNow", UITestClock.at(17, 20)]
        app.launch()

        let log = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "I walked Yo-Yo")).firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 30))
        log.tap()
        XCTAssertTrue(app.staticTexts["Who walked Yo-Yo?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["WHAT HAPPENED"].exists || app.staticTexts["What happened"].exists, "One heading for the row, on any routine")
        let pee = app.buttons["💧 Pee"], poo = app.buttons["💩 Poo"], limping = app.buttons["🩹 Limping"], nothing = app.buttons["🤷 Nothing"]
        XCTAssertTrue(pee.isSelected && poo.isSelected, "Pee and Poo start ticked, as they always have")
        XCTAssertFalse(limping.isSelected, "The household's own starts unticked")
        nothing.tap()
        XCTAssertTrue(nothing.isSelected && !pee.isSelected && !poo.isSelected, "Nothing clears them all")
        pee.tap()
        limping.tap()
        XCTAssertTrue(limping.isSelected && !nothing.isSelected)
        snapshot("care-options-20-log-sheet")

        app.buttons["10 min"].tap()
        app.buttons["James"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save walk'")).firstMatch.tap()
        let done = app.buttons["Back to today"]
        XCTAssertTrue(done.waitForExistence(timeout: 15), "Saving a walk celebrates")
        XCTAssertTrue(done.waitForNonExistence(timeout: 15), "The celebration goes by itself")

        let walk = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "walked Yo-Yo · 10 min", "🩹")).firstMatch
        XCTAssertTrue(walk.waitForExistence(timeout: 10), "The walk's row says what was ticked")
        XCTAssertTrue(walk.label.contains("💧"), walk.label)
        XCTAssertFalse(walk.label.contains("💩"), walk.label)
        snapshot("care-options-21-logged")
    }
}
