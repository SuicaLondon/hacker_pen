import XCTest

/// In seconds. The computers of the CI are slow.
private let patience: TimeInterval = 20

extension XCUIElement {
    func appears() -> Bool { waitForExistence(timeout: patience) }

    func disappears() -> Bool { waitForNonExistence(timeout: patience) }

    /// The tap of the system gives up after two seconds, and it hits what is behind a sheet that is still on its way.
    func tapWhenReady() {
        _ = wait(for: \.isHittable, toEqual: true, timeout: patience)
        tap()
    }
}

/// The app with made-up stories, so that the tests need no network.
@MainActor
final class ReaderApp {
    private let app = XCUIApplication()

    init() {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-fixtures"]
        app.launch()
    }

    /// Whether there is room for more than one thing on the screen.
    static var isWide: Bool { XCUIScreen.main.screenshot().image.size.width > 700 }

    /// The front page, or the open article.
    var page: XCUIElement { app.scrollViews.firstMatch }

    /// The label of a story also has its facts and its teaser.
    func story(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

    /// Opens the comments or the summary. Where they are beside or below the article, it is a switch.
    func panelButton(_ label: String) -> XCUIElement {
        (Self.isWide ? app.switches : app.buttons)[label].firstMatch
    }

    /// The label ends with the current value.
    func setting(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }

    /// A text that contains this part.
    func hint(_ part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    var keyField: XCUIElement { app.secureTextFields["API key"].firstMatch }

    func press(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags = []) {
        app.typeKey(key, modifierFlags: modifiers)
    }

    /// Turns the device by a quarter and waits until the window has followed.
    func turns(to orientation: UIDeviceOrientation) -> Bool {
        let window = app.windows.firstMatch
        let height = window.frame.height
        XCUIDevice.shared.orientation = orientation
        return window.wait(for: \.frame.width, toEqual: height, timeout: patience)
    }

    /// Turned sideways, an iPad opens the sidebar by itself, and that can take the room for a column.
    func closeSidebar() {
        let button = app.buttons["Hide Sidebar"].firstMatch
        guard button.waitForExistence(timeout: 2) else { return }
        button.tapWhenReady()
        _ = button.disappears()
    }

    /// Something behind the settings can have a button with the same name.
    func closeSettings() {
        app.navigationBars["Settings"].buttons["Close"].tapWhenReady()
    }

    /// Moves a finger up or down on something, and stays above a sheet that covers the lower half of the screen.
    func drag(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }

    /// Moves a finger from the left edge of the screen to its middle.
    func swipeFromEdge() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: middle)
    }
}
