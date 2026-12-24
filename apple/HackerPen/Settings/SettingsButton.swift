import HackerPenKit
import SwiftUI

/// Opens the settings, which are a window on the Mac and a sheet elsewhere.
struct SettingsButton: View {
    @Environment(Reader.self) private var reader

    var body: some View {
        #if os(macOS)
        SettingsLink {
            Label("Settings", systemImage: "gearshape")
        }
        #else
        Button("Settings", systemImage: "gearshape") { reader.showsSettings = true }
        #endif
    }
}
