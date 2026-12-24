import XCUIAutomation

/// The app with made-up stories, so that the tests need no network.
final class ReaderApp {
    private let app = XCUIApplication()

    init() {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-fixtures"]
        app.launch()
    }

    /// An app that a test leaves open quits a moment later, and takes the next launch with it.
    isolated deinit {
        app.terminate()
    }

    func relaunch() {
        app.launch()
    }

    /// Whether several columns fit on the screen.
    static var isWide: Bool { XCUIScreen.main.screenshot().image.size.width > 700 }

    var stories: XCUIElement { app.collectionViews.firstMatch }

    var article: XCUIElement { app.scrollViews.firstMatch }

    /// The label of a row starts with the rank, so the title is somewhere inside.
    func story(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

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

    /// Waits until the sheet around the element has arrived. An earlier tap would hit what is behind, and close the sheet.
    func tapInSheet(_ element: XCUIElement) {
        _ = element.wait(for: \.isHittable, toEqual: true, timeout: 5)
        element.tap()
    }

    func press(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags = []) {
        app.typeKey(key, modifierFlags: modifiers)
    }

    /// Turns the device by a quarter and waits until the window has followed.
    func turns(to orientation: UIDeviceOrientation) -> Bool {
        let window = app.windows.firstMatch
        let height = window.frame.height
        XCUIDevice.shared.orientation = orientation
        return window.wait(for: \.frame.width, toEqual: height, timeout: 5)
    }

    func scrollStories() {
        stories.swipeUp()
        stories.swipeUp()
    }

    /// Moves a finger from the left edge of the screen to its middle.
    func swipeFromEdge() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: middle)
    }
}
