import Testing
import XCUIAutomation

/// What works the same in every layout.
struct ReadingTests {
    let reader = ReaderApp()

    @Test func `A list that cannot be loaded offers another try`() {
        #expect(reader.story("Show how a compiler works").waitForExistence(timeout: 5))
        reader.button("Show").tap()
        #expect(reader.text("Failed to load stories.").waitForExistence(timeout: 5))
        #expect(reader.button("Try again").exists)
    }

    @Test func `A refresh that fails says so where the reader is`() {
        #expect(reader.story("Show how a compiler works").waitForExistence(timeout: 5))
        reader.button("New").tap()
        #expect(reader.story("Story number 101").waitForExistence(timeout: 5))
        reader.scrollStories()
        #expect(!reader.story("Story number 101").exists)

        reader.press("j", .command)
        reader.press("r", .command)
        #expect(reader.hint("Could not refresh.").waitForExistence(timeout: 5))
        #expect(!reader.story("Story number 101").exists)
    }

    @Test func `A comment leads to the profile of its author`() {
        reader.story("Show how a compiler works").tap()
        reader.button("Comments (4)").tap()
        #expect(reader.text("You are welcome.").waitForExistence(timeout: 5))
        reader.button("ada").tap()
        #expect(reader.text("Karma").waitForExistence(timeout: 5))
        #expect(reader.text("Writes about analytical engines.").exists)
    }

    @Test func `A summary asks for a key and a model first`() {
        reader.story("Show how a compiler works").tap()
        reader.button("Summary").tap()
        #expect(reader.text("Add an AI API key in Settings first.").waitForExistence(timeout: 5))

        chooseModel(from: reader.button("Settings"))

        reader.tapInSheet(reader.button("Generate summary"))
        #expect(reader.text("Takeaway: it is simpler than it looks.").waitForExistence(timeout: 5))
    }

    @Test func `A comment can be translated and shown in the original again`() {
        chooseModel(from: reader.button("Settings"))
        reader.story("Show how a compiler works").tap()
        reader.button("Comments (4)").tap()

        reader.button("Translate comment").tap()
        #expect(reader.text("Translated comment.").waitForExistence(timeout: 5))
        reader.button("Show original").tap()
        #expect(reader.hint("They are short.").waitForExistence(timeout: 5))
        #expect(!reader.text("Translated comment.").exists)
    }

    @Test func `The keyboard opens the discussion and leads back step by step`() {
        reader.story("What are you reading?").tap()
        let article = reader.text("Something about compilers.")
        #expect(article.waitForExistence(timeout: 5))
        // The simulator of the iPhone Duo ignores the first key.
        reader.press("j", .command)

        reader.press("b", [.command, .shift])
        #expect(reader.text("No comments yet").waitForExistence(timeout: 5))
        reader.press("[", .command)
        #expect(reader.text("No comments yet").waitForNonExistence(timeout: 5))
        #expect(article.exists)
        reader.press("[", .command)
        #expect(article.waitForNonExistence(timeout: 5))
    }

    @Test func `The keyboard opens the settings and reaches nothing behind them`() {
        reader.story("What are you reading?").tap()
        // The simulator of the iPhone Duo ignores the first key.
        reader.press("j", .command)

        reader.press(",", .command)
        reader.setting("Active model").tap()
        #expect(reader.text("Add an API key to choose a model.").waitForExistence(timeout: 5))
        reader.press("[", .command)
        #expect(reader.setting("Active model").waitForExistence(timeout: 5))
        reader.press("[", .command)

        reader.button("Close").tap()
        #expect(reader.text("Something about compilers.").waitForExistence(timeout: 5))
    }

    /// Saves a key, chooses the first model and closes the settings.
    private func chooseModel(from settings: XCUIElement) {
        settings.tap()
        reader.tapInSheet(reader.setting("Active model"))
        reader.setting("OpenAI").tap()
        reader.keyField.tap()
        reader.keyField.typeText("test-key")
        reader.button("Save").tap()
        reader.button("gpt-6-luna").tap()
        reader.button("BackButton").tap()
        reader.button("Close").tap()
    }
}
