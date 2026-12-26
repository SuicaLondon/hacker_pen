import UIKit
import XCTest

/// Only for iPads. After a launch, iPhone simulators often give the keys to the system, even in Apple's own apps.
final class KeyboardTests: ReaderTestCase {
    override class var fitsDevice: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func testRefreshThatFailsSaysSoWhereTheReaderIs() {
        XCTAssertTrue(reader.story("Show how a compiler works").appears())
        reader.button("New").tapWhenReady()
        XCTAssertTrue(reader.story("Story number 101").appears())
        reader.page.swipeUp()
        reader.page.swipeUp()
        XCTAssertFalse(reader.story("Story number 101").isHittable)

        wakeKeyboard()
        reader.press("r", .command)
        XCTAssertTrue(reader.hint("Could not refresh.").appears())
        XCTAssertFalse(reader.story("Story number 101").isHittable)
    }

    func testNextStoryOpensWithoutTheList() {
        reader.story("Show how a compiler works").tapWhenReady()
        XCTAssertTrue(reader.panelButton("Comments (4)").appears())

        wakeKeyboard()
        reader.press(XCUIKeyboardKey.downArrow.rawValue, [.command, .option])
        XCTAssertTrue(reader.text("Something about compilers.").appears())
        reader.press(XCUIKeyboardKey.upArrow.rawValue, [.command, .option])
        XCTAssertTrue(reader.panelButton("Comments (4)").appears())
    }

    func testDiscussionOpensAndLeadsBackStepByStep() {
        reader.story("What are you reading?").tapWhenReady()
        let article = reader.text("Something about compilers.")
        XCTAssertTrue(article.appears())

        wakeKeyboard()
        reader.press("b", [.command, .shift])
        XCTAssertTrue(reader.text("No comments yet").appears())
        reader.press("[", .command)
        XCTAssertTrue(reader.text("No comments yet").disappears())
        XCTAssertTrue(article.exists)
        // An iPad takes this for Escape, which tests cannot press.
        reader.press(".", .command)
        XCTAssertTrue(article.disappears())
    }

    func testSettingsOpenAndNothingBehindThemReacts() {
        let story = reader.story("What are you reading?")
        XCTAssertTrue(story.appears())
        // The system opens its own settings with this key as long as it does not know the shortcuts of the app.
        wakeKeyboard()
        story.tapWhenReady()
        XCTAssertTrue(reader.text("Something about compilers.").appears())

        reader.press(",", .command)
        reader.setting("Active model").tapWhenReady()
        XCTAssertTrue(reader.text("Add an API key to choose a model.").appears())
        reader.press("[", .command)
        XCTAssertTrue(reader.setting("Active model").appears())
        reader.press("[", .command)

        reader.closeSettings()
        XCTAssertTrue(reader.text("Something about compilers.").appears())
    }

    /// The system learns the shortcuts of the app only after the first key since its launch, and sometimes only after the
    /// second. So a key without a meaning goes first, twice.
    private func wakeKeyboard() {
        reader.press("j", .command)
        reader.press("j", .command)
    }
}
