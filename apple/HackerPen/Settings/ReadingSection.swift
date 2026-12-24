#if os(iOS)
import SwiftUI

/// How the web page of an article uses the screen.
struct ReadingSection: View {
    static let extendsPageToTopKey = "reading.extendsPageToTop"

    @AppStorage(extendsPageToTopKey) private var extendsPageToTop = true

    var body: some View {
        Section {
            Toggle("Extend page to top", isOn: $extendsPageToTop)
        } header: {
            Text("Reading")
        } footer: {
            Text("Show web content behind the status bar when the header hides.")
        }
    }
}
#endif
