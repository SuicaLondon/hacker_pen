import Testing
import XCUIAutomation

/// The layout with several columns.
@Suite(.enabled { await ReaderApp.isWide })
struct WideLayoutTests {
    let reader = ReaderApp()

    @Test func `Stories are beside the article after a launch that follows hidden stories`() throws {
        reader.story("What are you reading?").tap()
        reader.button("Hide News").tap()
        try expectColumnsAfterRelaunch()
    }

    @Test func `Stories are beside the article after a launch that follows an open panel`() throws {
        reader.story("What are you reading?").tap()
        reader.button("Comments (0)").tap()
        try expectColumnsAfterRelaunch()
    }

    /// The system restores the columns of the last launch, but the app starts with the stories.
    private func expectColumnsAfterRelaunch() throws {
        try #require(reader.button("Show News").waitForExistence(timeout: 5))
        reader.relaunch()
        reader.story("What are you reading?").tap()

        let hideNews = reader.button("Hide News")
        try #require(hideNews.waitForExistence(timeout: 5))
        #expect(hideNews.frame.minX >= reader.stories.frame.maxX)
        #expect(hideNews.isHittable)
    }

    @Test func `The panel stays beside the article when the screen turns`() {
        reader.story("What are you reading?").tap()
        reader.button("Comments (0)").tap()
        #expect(reader.text("No comments yet").waitForExistence(timeout: 5))

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            #expect(reader.turns(to: orientation))
            #expect(reader.text("No comments yet").isHittable)
            #expect(reader.text("Something about compilers.").isHittable)
        }
    }

    @Test func `Stories keep their place while they are hidden`() throws {
        reader.story("What are you reading?").tap()
        reader.stories.swipeUp()
        let row = reader.story("Story number 12")
        let place = row.frame.minY

        reader.button("Hide News").tap()
        try #require(reader.button("Show News").waitForExistence(timeout: 5))
        reader.button("Show News").tap()
        try #require(reader.button("Hide News").waitForExistence(timeout: 5))

        #expect(abs(row.frame.minY - place) < 1)
    }
}
