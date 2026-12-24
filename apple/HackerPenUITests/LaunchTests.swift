import Testing
import XCUIAutomation

@MainActor
struct LaunchTests {
    @Test func `The app starts`() {
        let app = XCUIApplication()
        app.launch()
        #expect(app.state == .runningForeground)
    }
}
