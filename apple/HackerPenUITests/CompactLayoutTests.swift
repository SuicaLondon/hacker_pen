import Testing
import XCUIAutomation

/// The layout that shows one thing at a time.
@Suite(.enabled { await !ReaderApp.isWide })
struct CompactLayoutTests {
    let reader = ReaderApp()

    @Test func `A swipe from the edge leads back while the header is hidden`() {
        reader.story("What are you reading?").tap()
        let back = reader.button("BackButton")
        #expect(back.waitForExistence(timeout: 5))

        reader.article.swipeUp()
        #expect(back.waitForNonExistence(timeout: 5))
        reader.swipeFromEdge()

        #expect(reader.story("Show how a compiler works").waitForExistence(timeout: 5))
    }

    @Test func `The article stays behind its comments`() {
        reader.story("What are you reading?").tap()
        reader.button("Comments (0)").tap()
        #expect(reader.text("No comments yet").waitForExistence(timeout: 5))
        reader.button("Close discussion").tap()
        #expect(reader.text("Something about compilers.").waitForExistence(timeout: 5))
    }
}
