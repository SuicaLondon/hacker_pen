import HackerPenKit
import SwiftUI

/// What the front page loads, and how the web page of an article uses the screen.
struct ReadingSections: View {
    #if os(iOS)
    static let extendsPageToTopKey = "reading.extendsPageToTop"

    @AppStorage(extendsPageToTopKey) private var extendsPageToTop = true
    #endif
    @Environment(Previews.self) private var previews

    var body: some View {
        @Bindable var previews = previews
        Section {
            Toggle("Show link previews", isOn: $previews.readsLinkedPages)
        } header: {
            #if os(iOS)
            Text("Reading")
            #endif
        } footer: {
            Text("Hacker Pen asks the linked websites for their pictures and descriptions. They can see the request.")
        }
        #if os(iOS)
        Section {
            Toggle("Extend page to top", isOn: $extendsPageToTop)
        } footer: {
            Text("Show web content behind the status bar when the header hides.")
        }
        #endif
    }
}
