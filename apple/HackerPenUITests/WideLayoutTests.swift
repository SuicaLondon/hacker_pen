import XCTest

/// The layout with several columns.
final class WideLayoutTests: ReaderTestCase {
    override class var fitsDevice: Bool { ReaderApp.isWide }

    func testStoriesAreBesideTheArticleAfterALaunchThatFollowsHiddenStories() {
        reader.story("What are you reading?").tapWhenReady()
        reader.button("Hide News").tapWhenReady()
        assertColumnsAfterRelaunch()
    }

    func testStoriesAreBesideTheArticleAfterALaunchThatFollowsAnOpenPanel() {
        reader.story("What are you reading?").tapWhenReady()
        reader.button("Comments (0)").tapWhenReady()
        assertColumnsAfterRelaunch()
    }

    /// The system restores the columns of the last launch, but the app starts with the stories.
    private func assertColumnsAfterRelaunch() {
        XCTAssertTrue(reader.button("Show News").appears())
        reader.relaunch()
        reader.story("What are you reading?").tapWhenReady()

        let hideNews = reader.button("Hide News")
        XCTAssertTrue(hideNews.appears())
        XCTAssertGreaterThanOrEqual(hideNews.frame.minX, reader.stories.frame.maxX)
        XCTAssertTrue(hideNews.isHittable)
    }

    func testPanelStaysBesideTheArticleWhenTheScreenTurns() {
        reader.story("What are you reading?").tapWhenReady()
        reader.button("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCTAssertTrue(reader.turns(to: orientation))
            XCTAssertTrue(reader.text("No comments yet").isHittable)
            XCTAssertTrue(reader.text("Something about compilers.").isHittable)
        }
    }

    func testStoriesKeepTheirPlaceWhileTheyAreHidden() {
        reader.story("What are you reading?").tapWhenReady()
        reader.stories.swipeUp()
        let row = reader.story("Story number 12")
        let place = row.frame.minY

        reader.button("Hide News").tapWhenReady()
        XCTAssertTrue(reader.button("Show News").appears())
        reader.button("Show News").tapWhenReady()
        XCTAssertTrue(reader.button("Hide News").appears())

        XCTAssertEqual(row.frame.minY, place, accuracy: 1)
    }
}
