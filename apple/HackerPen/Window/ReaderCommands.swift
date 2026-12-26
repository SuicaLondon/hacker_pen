import HackerPenKit
import SwiftUI

/// What the menus and the keyboard do with the window in front.
struct ReaderCommands: Commands {
    @FocusedValue(Reader.self) private var reader

    var body: some Commands {
        #if os(macOS)
        // An iPad has its own item for this.
        SidebarCommands()
        #endif
        CommandGroup(before: .sidebar) {
            ReadingMenu(reader: reader)
            Divider()
        }
        #if os(iOS)
        // The standard item opens the settings of the system, where there is nothing about this app.
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { reader?.showsSettings = true }
                .keyboardShortcut(",")
                .disabled(reader?.isCovered ?? true)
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
        Button("Reload Comments") {
            guard let article = reader?.article else { return }
            Task { await article.refreshComments() }
        }
        .keyboardShortcut("r", modifiers: [.command, .shift])
        .disabled(reader?[isOpen: .comments] != true || reader?.isCovered == true)

        Divider()

        NeighborButton(title: "Next Story", reader: reader, distance: 1)
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        NeighborButton(title: "Previous Story", reader: reader, distance: -1)
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])

        Divider()

        Group {
            Button(reader?.showsNews == false ? "Show News" : "Hide News") {
                withAnimation { reader?.showsNews.toggle() }
            }
            .keyboardShortcut("b")
            Button(reader?[isOpen: .comments] == true ? "Hide Comments" : "Show Comments") {
                reader?[isOpen: .comments].toggle()
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            Button(reader?[isOpen: .summary] == true ? "Hide Summary" : "Show Summary") {
                reader?[isOpen: .summary].toggle()
            }
            .disabled(reader?.article?.summary == nil)
        }
        .disabled(reader?.article == nil || reader?.isCovered == true)
        Button("Back") { reader?.goBack() }
            .keyboardShortcut("[")
            // The system uses the same key to go back in the settings.
            .disabled(reader?.article == nil || reader?.showsSettings == true)
    }
}

/// Opens the story before or after the current one.
private struct NeighborButton: View {
    let title: LocalizedStringKey
    let reader: Reader?
    let distance: Int

    var body: some View {
        let story = reader?.isCovered == false ? reader?.neighbor(distance) : nil
        Button(title) {
            if let story { reader?.open(story) }
        }
        .disabled(story == nil)
    }
}
