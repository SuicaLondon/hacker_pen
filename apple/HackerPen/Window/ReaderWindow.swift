import HackerPenKit
import SwiftUI

/// The content of one window: a tab for every feed.
///
/// The system makes a sidebar of the tabs where there is room for one, and a tab bar elsewhere.
struct ReaderWindow: View {
    @State private var reader: Reader
    @Environment(\.scenePhase) private var scenePhase

    init(services: Services) {
        _reader = State(initialValue: Reader(services: services))
    }

    var body: some View {
        TabView(selection: $reader.feed) {
            #if os(macOS)
            TabSection("Hacker News") {
                ForEach(Feed.allCases) { feed in
                    Tab(feed.title, systemImage: feed.symbol, value: feed) { FeedStack(feed: feed, reader: reader) }
                }
            }
            #else
            ForEach(Feed.allCases) { feed in
                Tab(feed.name, systemImage: feed.symbol, value: feed) { FeedStack(feed: feed, reader: reader) }
            }
            #endif
        }
        .tabViewStyle(.sidebarAdaptable)
        .background { EscapeKey(reader: reader) }
        #if os(iOS)
        // On an iPad, the sidebar takes the room of the column beside an article. The reader can still open it.
        .defaultAdaptableTabBarPlacement(.tabBar)
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $reader.showsSettings) { SettingsView() }
        #endif
        .environment(reader)
        .focusedSceneValue(reader)
        .onAppear { reader.updateNews() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { reader.updateNews() }
        }
        #if os(macOS)
        // The system would use the color that the reader has chosen for all apps.
        .tint(.brand)
        .frame(minWidth: 600, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
        .containerBackground(.paper, for: .window)
        #endif
    }
}

/// The front page of a feed, and the article that was opened from it.
private struct FeedStack: View {
    let feed: Feed
    @Bindable var reader: Reader
    @State private var fitsColumn = false
    @State private var fold: CGRect?

    var body: some View {
        NavigationStack {
            FrontPage(store: reader.store(for: feed))
                .navigationDestination(isPresented: $reader[hasArticleIn: feed]) {
                    ArticleScreen(reader: reader)
                }
        }
        .onGeometryChange(for: Bool.self) { Reader.fitsColumn(in: $0.size) } action: { fitsColumn = $0 }
        #if os(iOS)
        .modifier(FoldObserver(fold: $fold))
        #endif
        // One side of the fold is always wide enough.
        .onChange(of: fitsColumn || fold != nil, initial: true) { reader.fitsColumn = $1 }
    }
}

/// Closes what was opened last. The system does that only for sheets.
private struct EscapeKey: View {
    let reader: Reader

    var body: some View {
        Button("Back") { reader.goBack() }
            .keyboardShortcut(.cancelAction)
            .disabled(reader.article == nil || reader.isCovered)
            .opacity(0)
            // Nothing at all for screen readers. Hidden with the usual modifier, it is still in their list.
            .accessibilityRepresentation { EmptyView() }
    }
}
