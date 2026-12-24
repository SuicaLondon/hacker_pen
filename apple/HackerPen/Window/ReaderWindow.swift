import HackerPenKit
import SwiftUI

/// The content of one window, in the layout that fits its size.
struct ReaderWindow: View {
    @State private var reader: Reader
    #if os(iOS)
    @State private var isFolded = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #else
    @State private var isNarrow = false
    #endif

    init(services: Services) {
        _reader = State(initialValue: Reader(services: services))
    }

    var body: some View {
        layout
            #if os(iOS)
            .sheet(isPresented: $reader.showsSettings) { SettingsView() }
            #endif
            .environment(reader)
            .focusedSceneValue(reader)
            .tint(.brand)
            #if os(iOS)
            .modifier(FoldObserver(isFolded: $isFolded))
            #else
            .frame(minWidth: 360, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
            .containerBackground(.paper, for: .window)
            .toolbarBackground(.paper, for: .windowToolbar)
            // The Mac has no size classes. A split view also has to know its room before it appears, because it ignores
            // changes to its columns while it does.
            .onGeometryChange(for: Reader.Room.self) { Reader.Room(width: $0.size.width) } action: {
                reader.room = $0
                chooseLayout()
            }
            .onChange(of: reader.isNewsResizing) { chooseLayout() }
            #endif
    }

    #if os(macOS)
    /// The Mac crashes when a list leaves the window while its size changes, so the layout stays until that is over.
    private func chooseLayout() {
        if !reader.isNewsResizing { isNarrow = reader.room == .oneColumn }
    }
    #endif

    @ViewBuilder private var layout: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            CompactReader(reader: reader)
        } else if #available(iOS 27.1, *), isFolded, reader.isPanelOpen, let article = reader.article {
            FoldedReader(article: article, reader: reader)
        } else {
            SplitReader(reader: reader)
        }
        #else
        if isNarrow {
            NarrowReader(reader: reader)
        } else {
            SplitReader(reader: reader)
        }
        #endif
    }
}
