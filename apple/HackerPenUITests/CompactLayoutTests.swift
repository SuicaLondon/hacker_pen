import XCTest

/// The layout that shows one thing at a time.
final class CompactLayoutTests: ReaderTestCase {
    override class var fitsDevice: Bool { !ReaderApp.isWide }

    func testSwipeFromTheEdgeLeadsBackWhileTheHeaderIsHidden() {
        reader.story("What are you reading?").tapWhenReady()
        let back = reader.button("BackButton")
        XCTAssertTrue(back.appears())

        reader.article.swipeUp()
        XCTAssertTrue(back.disappears())
        reader.swipeFromEdge()

        XCTAssertTrue(reader.story("Show how a compiler works").appears())
    }

    func testArticleStaysBehindItsComments() {
        reader.story("What are you reading?").tapWhenReady()
        reader.button("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())
        reader.button("Close discussion").tapWhenReady()
        XCTAssertTrue(reader.text("Something about compilers.").appears())
    }
}
