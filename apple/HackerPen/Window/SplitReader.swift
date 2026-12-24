import HackerPenKit
import SwiftUI

/// The stories and the article next to each other.
struct SplitReader: View {
    let reader: Reader
    #if os(macOS)
    /// Whether the reader has just dragged the divider over the stories, although nothing could bring them back.
    @State private var hasLostNews = false
    #endif

    var body: some View {
        NavigationSplitView(columnVisibility: columns) {
            StoriesColumn(reader: reader)
                // `NewsButton` takes its place.
                .toolbar(removing: .sidebarToggle)
                // Has no effect when another modifier for the column follows.
                .navigationSplitViewColumnWidth(min: 260, ideal: 320)
        } detail: {
            #if os(iOS)
            ArticleAndPanel(reader: reader)
            #else
            ArticleColumn(reader: reader)
            #endif
        }
        // Otherwise the stories cover the article on an iPad held upright.
        .navigationSplitViewStyle(.balanced)
        #if os(macOS)
        .modifier(PanelInspector(reader: reader))
        // The split view only follows changes, so it has to see first that the stories are gone.
        .task(id: hasLostNews) { hasLostNews = false }
        #else
        // The system chooses this layout only where at least two columns fit.
        .onGeometryChange(for: Reader.Room.self) { max(.twoColumns, Reader.Room(width: $0.size.width)) } action: { room in
            reader.room = room
        }
        #endif
    }

    /// The system also reports columns that it hides or shows by itself, for example when the window changes its size, and
    /// it does so late. None of that is a decision of the reader, except when they drag the divider to the edge.
    private var columns: Binding<NavigationSplitViewVisibility> {
        Binding {
            #if os(macOS)
            if hasLostNews { return .detailOnly }
            #endif
            return reader.showsNews ? .all : .detailOnly
        } set: { columns in
            #if os(macOS)
            let showsNews = columns != .detailOnly
            guard showsNews != reader.showsNews, isDraggingDivider else { return }
            if reader.article == nil { hasLostNews = true } else { reader.toggleNews() }
            #endif
        }
    }

    #if os(macOS)
    private var isDraggingDivider: Bool {
        // Somebody who drags an edge of the window causes the same events.
        guard let event = NSApp.currentEvent, event.type == .leftMouseDragged else { return false }
        return event.window?.inLiveResize == false
    }
    #endif
}

extension Reader.Room {
    /// What fits side by side: the stories in 320 points, a readable article in 400 and the panel in 380.
    nonisolated init(width: CGFloat) {
        self = switch width {
        case ..<720: .oneColumn
        case ..<1100: .twoColumns
        default: .threeColumns
        }
    }
}

#if os(iOS)
/// Takes the place of an inspector. That one covers the article where less than about 400 points are left for it, for example
/// on an iPad mini held upright, and closes itself when the window gets narrower.
private struct ArticleAndPanel: View {
    let reader: Reader
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        HStack(spacing: 0) {
            ArticleColumn(reader: reader)
            if reader.isPanelOpen, let article = reader.article {
                PanelColumn(article: article, reader: reader)
                    .containerRelativeFrame(.horizontal) { width, _ in min(380, width / 2) }
                    .overlay(alignment: .leading) { Divider().ignoresSafeArea() }
                    .transition(reducesMotion ? .opacity.animation(.default) : .move(edge: .trailing))
            }
        }
        .animation(reducesMotion ? nil : .default, value: reader.isPanelOpen)
        .modifier(PermanentHeader())
    }
}

/// Keeps the title and the buttons in place. On an iPhone Duo they leave while something scrolls, even if it is not the
/// article but the comments beside it.
struct PermanentHeader: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            content
        }
    }
}
#else
private struct PanelInspector: ViewModifier {
    @Bindable var reader: Reader

    func body(content: Content) -> some View {
        content.inspector(isPresented: $reader.isPanelOpen) {
            if let article = reader.article {
                PanelColumn(article: article, reader: reader)
                    .inspectorColumnWidth(min: 340, ideal: 380, max: 480)
            }
        }
    }
}
#endif

struct StoriesColumn: View {
    @Bindable var reader: Reader

    var body: some View {
        let store = reader.store(for: reader.feed)
        FeedList(store: store, rowSize: .small, selection: $reader.selectedStoryID)
            .id(store.feed)
            #if os(macOS)
            .background { LiveResizeObserver(isResizing: $reader.isNewsResizing) }
            #endif
            .safeAreaBar(edge: .top) {
                Picker("Feed", selection: $reader.feed) {
                    ForEach(Feed.allCases) { feed in
                        Text(feed.name).tag(feed)
                    }
                }
                .segmented()
                .allowsHitTesting(!reader.isNewsResizing)
                .padding(.horizontal, Spacing.medium)
                .padding(.bottom, Spacing.small)
            }
            .navigationTitle(reader.feed.title)
            .toolbar {
                // On the Mac, the buttons of a hidden column move next to those of the article.
                if reader.showsNews {
                    ToolbarItem {
                        Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
                            .disabled(store.isRefreshing)
                            .help("Refresh")
                    }
                }
                #if os(iOS)
                ToolbarItem { SettingsButton() }
                #endif
            }
    }
}

private struct ArticleColumn: View {
    let reader: Reader

    var body: some View {
        Group {
            if let article = reader.article {
                ArticleView(article: article)
                    .id(article)
                    #if os(iOS)
                    // By itself, a web page leaves a gap at the bottom of an iPad window that does not fill the screen.
                    .ignoresSafeArea(.container, edges: article.page == nil ? [] : .bottom)
                    #endif
            } else {
                EmptyStateView(
                    title: "Choose a story",
                    symbol: "newspaper",
                    message: "Its article, comments and summary open here."
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.paper)
        .toolbar {
            if let article = reader.article {
                ArticleActions(article: article, reader: reader)
            }
        }
    }
}

/// What can be done with an article that shares the window with other columns.
struct ArticleActions: ToolbarContent {
    let article: Article
    let reader: Reader

    #if os(iOS)
    private static let newsPlacement = ToolbarItemPlacement.topBarLeading
    #else
    private static let newsPlacement = ToolbarItemPlacement.navigation
    #endif

    var body: some ToolbarContent {
        ToolbarItem(placement: Self.newsPlacement) { NewsButton(reader: reader).floatingButtonStyle() }
        ToolbarItemGroup(placement: .primaryAction) {
            Group {
                Button("Comments (\(article.story.commentCount))", systemImage: "bubble.left.and.bubble.right") {
                    reader.show(.comments)
                }
                .help("Comments (\(article.story.commentCount))")
                Button("Summary", systemImage: "sparkles") { reader.show(.summary) }
                    .disabled(article.summary == nil)
                    .help("Summary")
                Button("Close article", systemImage: "xmark") { reader.closeArticle() }
                    // Escape closes the panel first.
                    .keyboardShortcut(reader.isPanelOpen ? nil : .cancelAction)
                    .help("Close article")
            }
            .floatingButtonStyle()
        }
    }
}

private struct NewsButton: View {
    let reader: Reader

    var body: some View {
        let title: LocalizedStringKey = reader.showsNews ? "Hide News" : "Show News"
        Button(title, systemImage: "sidebar.leading") {
            withAnimation { reader.toggleNews() }
        }
        .help(title)
    }
}
