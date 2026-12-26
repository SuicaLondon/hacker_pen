import XCTest

/// The layout that shows one thing at a time.
final class CompactLayoutTests: ReaderTestCase {
    override class var fitsDevice: Bool { !ReaderApp.isWide }

    func testSwipeFromTheEdgeLeadsBackWhileTheHeaderIsHidden() {
        reader.story("What are you reading?").tapWhenReady()
        let back = reader.button("BackButton")
        XCTAssertTrue(back.appears())

        reader.page.swipeUp()
        XCTAssertTrue(back.disappears())
        reader.swipeFromEdge()

        XCTAssertTrue(reader.story("Show how a compiler works").appears())
    }

    func testArticleStaysWhereItIsAndScrollsAboveItsComments() {
        reader.story("What are you reading?").tapWhenReady()
        let article = reader.text("Something about compilers.")
        XCTAssertTrue(article.appears())
        let place = article.frame

        reader.panelButton("Comments (0)").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").appears())
        XCTAssertEqual(article.frame, place)
        reader.drag(article, by: -100)
        XCTAssertLessThan(article.frame.minY, place.minY)
        XCTAssertTrue(reader.text("No comments yet").exists)

        reader.button("Close").tapWhenReady()
        XCTAssertTrue(reader.text("No comments yet").disappears())
        XCTAssertTrue(article.exists)
    }
}
