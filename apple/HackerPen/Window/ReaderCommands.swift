import HackerPenKit
import SwiftUI

/// What the menus and the keyboard do with the window in front.
struct ReaderCommands: Commands {
    @FocusedValue(Reader.self) private var reader

    var body: some Commands {
        #if os(iOS)
        // The standard item hides the stories even without an article, and then nothing would bring them back.
        CommandGroup(replacing: .sidebar) { ReadingMenu(reader: reader) }
        // The standard item opens the settings of the system, where there is nothing about this app.
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { reader?.showsSettings = true }
                .keyboardShortcut(",")
                .disabled(reader?.isCovered ?? true)
        }
        #else
        CommandGroup(before: .sidebar) {
            ReadingMenu(reader: reader)
            Divider()
        }
        #endif
        // There is no help book, and the standard item would only say so.
        CommandGroup(replacing: .help) {}
    }
}

private struct ReadingMenu: View {
    let reader: Reader?

    var body: some View {
        Group {
            Picker("Feed", selection: reader.map { Bindable($0).feed } ?? .constant(.top)) {
                ForEach(Feed.allCases) { feed in
                    Text(feed.title).tag(feed)
                }
            }
            Button("Refresh News") {
                guard let reader else { return }
                Task { await reader.store(for: reader.feed).refresh() }
            }
            .keyboardShortcut("r")
        }
        .disabled(reader?.isCovered ?? true)

        Divider()

        Group {
            Button(reader?.showsNews == false ? "Show News" : "Hide News") {
                withAnimation { reader?.toggleNews() }
            }
            .keyboardShortcut("b")
            Button(reader?.isPanelOpen == true ? "Hide Discussion" : "Show Discussion") {
                reader?.isPanelOpen.toggle()
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
        }
        .disabled(reader?.article == nil || reader?.isCovered == true)
        Button("Back") { reader?.goBack() }
            .keyboardShortcut("[")
            // The system uses the same key to go back in the settings.
            .disabled(reader?.article == nil || reader?.showsSettings == true)
    }
}
