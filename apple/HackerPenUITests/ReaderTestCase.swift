import XCTest

/// The base of all tests. They use XCTest, because UI tests cannot use Swift Testing before Xcode 27.3.
@MainActor
class ReaderTestCase: XCTestCase {
    /// Opens the app at its first use in a test.
    private(set) lazy var reader = ReaderApp()

    /// Whether the tests are for the device they run on.
    class var fitsDevice: Bool { true }

    // Not async. After a failure, XCTest would end the whole run instead of trying the test again.
    nonisolated override func setUpWithError() throws {
        let tests = Self.self
        try XCTSkipUnless(MainActor.assumeIsolated { tests.fitsDevice }, "This is for another device.")
        continueAfterFailure = false
    }
}
