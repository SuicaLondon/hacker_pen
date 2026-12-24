import HackerPenKit
import SwiftUI

/// The content of one window.
struct ReaderWindow: View {
    @State private var reader: Reader

    init(services: Services) {
        _reader = State(initialValue: Reader(services: services))
    }

    var body: some View {
        layout
            #if os(iOS)
            .sheet(isPresented: $reader.showsSettings) { SettingsView() }
            #endif
            .environment(reader)
            .tint(.brand)
            #if os(macOS)
            .frame(minWidth: 360, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
            .containerBackground(.paper, for: .window)
            .toolbarBackground(.paper, for: .windowToolbar)
            #endif
    }

    @ViewBuilder private var layout: some View {
        #if os(iOS)
        CompactReader(reader: reader)
        #else
        FeedList(store: reader.store(for: reader.feed), rowSize: .large, selection: $reader.selectedStoryID)
        #endif
    }
}
