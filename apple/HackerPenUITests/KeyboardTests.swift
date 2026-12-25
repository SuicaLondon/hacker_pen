import UIKit
import XCTest

/// Only for iPads. After a launch, iPhone simulators often give the keys to the system, even in Apple's own apps.
final class KeyboardTests: ReaderTestCase {
    override class var fitsDevice: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func testRefreshThatFailsSaysSoWhereTheReaderIs() {
        XCTAssertTrue(reader.story("Show how a compiler works").appears())
        reader.button("New").tapWhenReady()
        XCTAssertTrue(reader.story("Story number 101").appears())
        reader.scrollStories()
        XCTAssertFalse(reader.story("Story number 101").exists)

        wakeKeyboard()
        reader.press("r", .command)
        XCTAssertTrue(reader.hint("Could not refresh.").appears())
        XCTAssertFalse(reader.story("Story number 101").exists)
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
        reader.press("[", .command)
        XCTAssertTrue(article.disappears())
    }

    func testSettingsOpenAndNothingBehindThemReacts() {
        reader.story("What are you reading?").tapWhenReady()

        wakeKeyboard()
        reader.press(",", .command)
        reader.setting("Active model").tapWhenReady()
        XCTAssertTrue(reader.text("Add an API key to choose a model.").appears())
        reader.press("[", .command)
        XCTAssertTrue(reader.setting("Active model").appears())
        reader.press("[", .command)

        reader.button("Close").tapWhenReady()
        XCTAssertTrue(reader.text("Something about compilers.").appears())
    }

    /// The system sometimes keeps the first key after a launch for itself, so one without a meaning goes first.
    private func wakeKeyboard() {
        reader.press("j", .command)
    }
}
