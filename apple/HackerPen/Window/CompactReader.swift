#if os(iOS)
import HackerPenKit
import SwiftUI
import WebKit

/// One thing at a time: a tab for every feed, and the article in front of its list.
struct CompactReader: View {
    @Bindable var reader: Reader

    var body: some View {
        TabView(selection: $reader.feed) {
            ForEach(Feed.allCases) { feed in
                Tab(feed.name, systemImage: feed.symbol, value: feed) { FeedStack(feed: feed, reader: reader) }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onAppear { reader.room = .oneColumn }
    }
}

private struct FeedStack: View {
    let feed: Feed
    @Bindable var reader: Reader

    var body: some View {
        NavigationStack {
            FeedList(store: reader.store(for: feed), rowSize: .large, selection: $reader.selectedStoryID)
                .navigationTitle(feed.title)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { SettingsButton() }
                }
                .navigationDestination(item: $reader[articleIn: feed]) { article in
                    ArticleScreen(article: article, reader: reader)
                }
        }
    }
}

/// The article on a screen of its own.
private struct ArticleScreen: View {
    let article: Article
    let reader: Reader

    @State private var header = Header()
    @AppStorage(ReadingSection.extendsPageToTopKey) private var extendsPageToTop = true
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        // A page that failed cannot be scrolled, so nothing could bring the header back.
        let hidesHeader = header.isHidden && article.page?.failure == nil
        let isWebPage = article.page != nil
        ArticleView(article: article)
            .onScrollGeometryChange(for: CGFloat.self, of: \.distanceFromTop) { header.move(to: $1) }
            .webViewOnScrollGeometryChange(for: CGFloat.self, of: \.distanceFromTop) { header.move(to: $1) }
            .overlay(alignment: .top) {
                if !isWebPage || !extendsPageToTop { StatusBarCover() }
            }
            .background { EscapeKey(reader: reader) }
            // The swipe leads back to the list, and not to the page before this one.
            .webViewBackForwardNavigationGestures(.disabled)
            .gesture(BackSwipe(isEnabled: hidesHeader, layoutDirection: layoutDirection) { reader.closeArticle() })
            .toolbarVisibility(hidesHeader ? .hidden : .visible, for: .navigationBar)
            .toolbarVisibility(.hidden, for: .tabBar)
            .toolbar {
                if isWebPage {
                    ToolbarItem(placement: .primaryAction) {
                        ExtendPageButton(extendsPageToTop: $extendsPageToTop)
                    }
                }
                ToolbarItem(placement: .bottomBar) { CommentsButton(article: article, reader: reader) }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    Button("Summary", systemImage: "sparkles") { reader.show(.summary) }
                        .floatingButtonStyle()
                        .disabled(article.summary == nil)
                }
            }
            .modifier(ArticlePanelSheet(article: article, reader: reader))
    }
}

/// Leads back to the list, like the button of the system, which knows only its own shortcut.
private struct EscapeKey: View {
    let reader: Reader

    var body: some View {
        Button("Close article") { reader.closeArticle() }
            .keyboardShortcut(reader.isPanelOpen || reader.isCovered ? nil : .cancelAction)
            .opacity(0)
            .accessibilityHidden(true)
    }
}

/// Follows the reader through the article. Only a change of `isHidden` updates the screen.
@Observable
private final class Header {
    private(set) var isHidden = false
    @ObservationIgnored private var visibility = HeaderVisibility()

    func move(to position: CGFloat) {
        visibility.move(to: position)
        guard visibility.isHidden != isHidden else { return }
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.18)) {
            isHidden = visibility.isHidden
        }
    }
}

extension ScrollGeometry {
    /// Leaves out the bounce at both ends, which is not a movement of the reader.
    fileprivate var distanceFromTop: CGFloat {
        let highest = contentSize.height + contentInsets.top + contentInsets.bottom - containerSize.height
        return max(0, min(contentOffset.y + contentInsets.top, highest))
    }
}

private struct ExtendPageButton: View {
    @Binding var extendsPageToTop: Bool

    var body: some View {
        Button { extendsPageToTop.toggle() } label: {
            if extendsPageToTop {
                Label("Keep page below status bar", systemImage: "arrow.down.to.line")
            } else {
                Label("Extend page to top", systemImage: "arrow.up.to.line")
            }
        }
        .tint(.ink)
    }
}

/// Keeps the article below the status bar when there is no header.
private struct StatusBarCover: View {
    var body: some View {
        Color.paper
            .ignoresSafeArea(edges: .top)
            .frame(height: 0)
    }
}

private struct CommentsButton: View {
    let article: Article
    let reader: Reader

    var body: some View {
        Button { reader.show(.comments) } label: {
            HStack(spacing: Spacing.small) {
                Image(systemName: "bubble.left.and.bubble.right")
                Text(article.story.commentCount, format: .number)
            }
        }
        .floatingButtonStyle()
        .accessibilityLabel("Comments (\(article.story.commentCount))")
    }
}
#endif
