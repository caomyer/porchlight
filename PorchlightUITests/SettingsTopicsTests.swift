import XCTest

/// The wall's Settings is a list of topics beside the one that is open
/// (docs/proposals/wall-settings.html): every topic opens from the list with a tap, says
/// what is true on its line, and fits across the wall.
@MainActor
final class SettingsTopicsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testEveryTopicOpensFromTheListAndSaysItsState() {
        let app = XCUIApplication.porchlight()
        app.launchArguments = ["-sampleHousehold", "-startScreen", "settings"]
        app.launch()

        let title = app.staticTexts["settings-page-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        XCTAssertEqual(title.label, "The Lake House", "Settings opens on the household")
        XCTAssertTrue(app.buttons["settings-topic-household"].isSelected)

        let window = app.windows.firstMatch.frame
        let topics: [(id: String, title: String, line: String, has: String)] = [
            ("sync", "iCloud sync", "Off · only on this iPad", "sync-switch"),
            ("calendars", "Calendars", "5 shown", "sharing-Mia"),
            ("companions", "Companions", "Yo-Yo · 2 routines", "Edit"),
            ("food", "Food diary", "On · 3 meals", "Keep a food diary"),
            ("chores", "Pitch in and Glow", "9 chores · 3 rewards", "New chore"),
            ("lists", "Lists", "Groceries · House", "new-list"),
            ("photoFrame", "Photo frame", "After 10 min · dims 10 PM", "show-photos"),
            ("thisDevice", "This iPad", "Shared screen · stays awake", "change-this-device"),
            ("household", "The Lake House", "2 people · 0 with the app", "add-person"),
        ]
        for topic in topics {
            let row = app.buttons["settings-topic-\(topic.id)"]
            XCTAssertEqual(row.label, topic.title)
            XCTAssertEqual(row.value as? String, topic.line, "\(topic.title) says its state")
            row.tap()
            XCTAssertTrue(row.isSelected, "\(topic.title) is the open one")
            XCTAssertEqual(title.label, topic.title)
            let landmark = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR label == %@", topic.has, topic.has)).firstMatch
            XCTAssertTrue(landmark.waitForExistence(timeout: 10), "\(topic.title) shows \(topic.has)")
            XCTAssertGreaterThan(landmark.frame.minX, app.buttons["settings-topic-household"].frame.maxX, "to the right of the list")
            XCTAssertLessThanOrEqual(landmark.frame.maxX, window.maxX, "and whole across the wall")
            snapshot("settings-\(topic.id)")
        }
    }

    /// A person is read first and changed in their sheet: the name on the list follows, and
    /// the sheet stays whole above the keyboard.
    func testAPersonIsRenamedInTheirSheet() {
        let app = XCUIApplication.porchlight()
        app.launchArguments = ["-sampleHousehold", "-startScreen", "settings"]
        app.launch()

        let mia = app.descendants(matching: .any)["family-Mia"]
        XCTAssertTrue(mia.waitForExistence(timeout: 30))
        XCTAssertEqual(app.textFields.count, 0, "Nothing on the page is a field until it is opened")
        mia.tap()
        let name = app.textFields["person-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("h")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let save = app.buttons["save-person"]
        XCTAssertLessThan(save.frame.maxY, app.keyboards.firstMatch.frame.minY, "Save stays above the keyboard")
        snapshot("settings-person-sheet")
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["family-Miah"].waitForExistence(timeout: 5), "The list shows the new name")
    }
}
