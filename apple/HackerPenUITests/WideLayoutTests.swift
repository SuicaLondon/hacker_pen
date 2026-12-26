import XCTest

/// The layout with the stories or the comments beside the article, or with the comments below it.
final class WideLayoutTests: ReaderTestCase {
    override class var fitsDevice: Bool { ReaderApp.isWide }

    /// The upright screen of most iPads has no room for a column.
    func testCommentsLeaveTheArticleWhereItIs() {
        reader.story("What are you reading?").tapWhenReady()
        assertCommentsLeaveTheArticleWhereItIs()
        XCTAssertTrue(reader.turns(to: .landscapeLeft))
        reader.closeSidebar()
        assertCommentsLeaveTheArticleWhereItIs()
    }

    private func assertCommentsLeaveTheArticleWhereItIs() {
        let article = reader.text("Something about compilers.")
        XCTAssertTrue(article.appears())
        let place = article.frame

        reader.panelButton("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())
        XCTAssertEqual(article.frame, place)

        reader.panelButton("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").disappears())
        XCTAssertEqual(article.frame, place)
    }

    func testCommentsStayOpenWhenTheScreenTurns() {
        reader.story("What are you reading?").tapWhenReady()
        reader.panelButton("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCTAssertTrue(reader.turns(to: orientation))
            XCTAssertTrue(reader.text("No comments yet").isHittable)
            XCTAssertTrue(reader.text("Something about compilers.").isHittable)
        }
    }

    func testStoriesKeepTheirPlaceBehindTheComments() {
        XCTAssertTrue(reader.turns(to: .landscapeLeft))
        reader.closeSidebar()
        reader.story("What are you reading?").tapWhenReady()
        reader.story("Story number 7").swipeUp()
        let story = reader.story("Story number 12")
        let place = story.frame

        reader.panelButton("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())
        XCTAssertFalse(story.isHittable)
        reader.panelButton("Comments (0)").tapWhenReady()

        XCTAssertTrue(story.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(story.frame, place)
    }

    func testStoriesBesideTheArticleStartAtTheOpenOne() {
        XCTAssertTrue(reader.turns(to: .landscapeLeft))
        reader.closeSidebar()
        let story = reader.story("Story number 20")
        for _ in 1...10 where !story.isHittable { reader.page.swipeUp(velocity: .slow) }
        story.tapWhenReady()

        // Only in the column, a story can be selected.
        XCTAssertTrue(story.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(story.isHittable)
    }

    func testStoriesBesideTheArticleCanBeHidden() {
        XCTAssertTrue(reader.turns(to: .landscapeLeft))
        reader.closeSidebar()
        reader.story("What are you reading?").tapWhenReady()
        let story = reader.story("Story number 4")
        XCTAssertTrue(story.appears())

        reader.button("Hide News").tapWhenReady()
        XCTAssertTrue(story.disappears())
        reader.button("Show News").tapWhenReady()
        XCTAssertTrue(story.appears())
    }
}
