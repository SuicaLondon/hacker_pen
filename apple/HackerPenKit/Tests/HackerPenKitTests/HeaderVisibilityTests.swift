import CoreGraphics
import HackerPenKit
import Testing

struct HeaderVisibilityTests {
    private var header = HeaderVisibility()

    private mutating func scroll(through positions: CGFloat...) {
        for position in positions { header.move(to: position) }
    }

    @Test mutating func `The header hides while the reader scrolls down`() {
        scroll(through: 0, 40, 79)
        #expect(!header.isHidden)
        scroll(through: 80)
        #expect(header.isHidden)
    }

    @Test mutating func `The page's own movement does not bring the header back`() {
        // The header is 54 points high, and the reader scrolls on by 12 points at a time.
        scroll(through: 0, 76, 88, 100, 58, 70, 82)
        #expect(header.isHidden)
    }

    @Test mutating func `The header returns after a short way up`() {
        scroll(through: 0, 500, 446, 460, 445)
        #expect(header.isHidden)
        scroll(through: 444)
        #expect(!header.isHidden)
    }

    @Test mutating func `The way up counts from the lowest position`() {
        scroll(through: 0, 500, 446, 440, 800, 790)
        #expect(header.isHidden)
        scroll(through: 784)
        #expect(!header.isHidden)
    }

    @Test mutating func `Small movements do not hide a header that has returned`() {
        scroll(through: 0, 500, 446, 400, 454, 430, 453)
        #expect(!header.isHidden)
        scroll(through: 454)
        #expect(header.isHidden)
    }

    @Test mutating func `A jump leaves the header as it is`() {
        header.jump(to: 5743)
        header.jump(to: 6000)
        scroll(through: 6023)
        #expect(!header.isHidden)
        scroll(through: 6024)
        #expect(header.isHidden)

        header.jump(to: 3000)
        scroll(through: 2985)
        #expect(header.isHidden)
        scroll(through: 2984)
        #expect(!header.isHidden)
    }

    @Test mutating func `The header is visible at the top`() {
        scroll(through: 0, 100, 20, 9)
        #expect(header.isHidden)
        scroll(through: 8)
        #expect(!header.isHidden)
    }
}
