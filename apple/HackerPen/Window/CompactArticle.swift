#if os(iOS)
import HackerPenKit
import SwiftUI
import WebKit

/// An article on a small screen, where the header makes room for it.
struct CompactReading: ViewModifier {
    let article: Article
    let reader: Reader
    /// In a larger window, this does nothing.
    let isEnabled: Bool

    @State private var header = Header()
    @AppStorage(ReadingSections.extendsPageToTopKey) private var extendsPageToTop = true
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        // A page that failed cannot be scrolled, so nothing could bring the header back.
        let hidesHeader = isEnabled && header.isHidden && article.page?.failure == nil
        content
            .onScrollGeometryChange(for: CGFloat.self, of: \.distanceFromTop) { header.move(to: $1) }
            .webViewOnScrollGeometryChange(for: CGFloat.self, of: \.distanceFromTop) {
                if article.page?.isReturning == true { header.jump(to: $1) } else { header.move(to: $1) }
            }
            .overlay(alignment: .top) {
                if isEnabled, article.page == nil || !extendsPageToTop { StatusBarCover() }
            }
            // The swipe leads back to the list, and not to the page before this one.
            .webViewBackForwardNavigationGestures(isEnabled ? .disabled : .automatic)
            .gesture(BackSwipe(isEnabled: hidesHeader, layoutDirection: layoutDirection) { reader.closeArticle() })
            .toolbarVisibility(hidesHeader ? .hidden : isEnabled ? .visible : .automatic, for: .navigationBar)
            // The next story starts at its top.
            .onChange(of: article) { header = Header() }
    }
}

/// Open the panel, close to the thumb.
struct CompactButtons: ToolbarContent {
    let article: Article
    let reader: Reader

    var body: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) {
            Button { reader.show(.comments) } label: { CommentsLabel(count: article.story.commentCount) }
                .floatingButtonStyle()
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button { reader.show(.summary) } label: { SummaryLabel() }
                .floatingButtonStyle()
                .disabled(article.summary == nil)
        }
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

    func jump(to position: CGFloat) {
        visibility.jump(to: position)
    }
}

extension ScrollGeometry {
    /// Leaves out the bounce at both ends, which is not a movement of the reader.
    fileprivate var distanceFromTop: CGFloat {
        let highest = contentSize.height + contentInsets.top + contentInsets.bottom - containerSize.height
        return max(0, min(contentOffset.y + contentInsets.top, highest))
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
#endif
