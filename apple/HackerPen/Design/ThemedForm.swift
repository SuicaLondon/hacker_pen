import SwiftUI

/// A form in the colors of the app. On the Mac it looks like the forms of other apps.
struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        Form { content }
            .formStyle(.grouped)
        #else
        Form { content.listRowBackground(Color.surfaceMuted) }
            .scrollContentBackground(.hidden)
            .background(.paper)
        #endif
    }
}
