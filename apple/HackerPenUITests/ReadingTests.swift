import XCTest

/// What works the same in every layout.
final class ReadingTests: ReaderTestCase {
    func testListThatCannotBeLoadedOffersAnotherTry() {
        XCTAssertTrue(reader.story("Show how a compiler works").appears())
        reader.button("Show").tapWhenReady()
        XCTAssertTrue(reader.text("Failed to load stories.").appears())
        XCTAssertTrue(reader.button("Try again").exists)
    }

    func testCommentLeadsToTheProfileOfItsAuthor() {
        reader.story("Show how a compiler works").tapWhenReady()
        reader.button("Comments (4)").tapWhenReady()
        XCTAssertTrue(reader.text("You are welcome.").appears())
        reader.button("ada").tapWhenReady()
        XCTAssertTrue(reader.text("Karma").appears())
        XCTAssertTrue(reader.text("Writes about analytical engines.").exists)
    }

    func testSummaryAsksForAKeyAndAModelFirst() {
        reader.story("Show how a compiler works").tapWhenReady()
        reader.button("Summary").tapWhenReady()
        XCTAssertTrue(reader.text("Add an AI API key in Settings first.").appears())

        chooseModel(from: reader.button("Settings"))

        reader.button("Generate summary").tapWhenReady()
        XCTAssertTrue(reader.text("Takeaway: it is simpler than it looks.").appears())
    }

    func testCommentCanBeTranslatedAndShownInTheOriginalAgain() {
        chooseModel(from: reader.button("Settings"))
        reader.story("Show how a compiler works").tapWhenReady()
        reader.button("Comments (4)").tapWhenReady()

        reader.button("Translate comment").tapWhenReady()
        XCTAssertTrue(reader.text("Translated comment.").appears())
        reader.button("Show original").tapWhenReady()
        XCTAssertTrue(reader.hint("They are short.").appears())
        XCTAssertFalse(reader.text("Translated comment.").exists)
    }

    /// Saves a key, chooses the first model and closes the settings.
    private func chooseModel(from settings: XCUIElement) {
        settings.tapWhenReady()
        reader.setting("Active model").tapWhenReady()
        reader.setting("OpenAI").tapWhenReady()
        reader.keyField.tapWhenReady()
        reader.keyField.typeText("test-key")
        reader.button("Save").tapWhenReady()
        reader.button("gpt-6-luna").tapWhenReady()
        reader.button("BackButton").tapWhenReady()
        reader.button("Close").tapWhenReady()
    }
}
