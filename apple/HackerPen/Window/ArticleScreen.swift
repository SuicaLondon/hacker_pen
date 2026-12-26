import HackerPenKit
import SwiftUI

/// The open article, in the layout that fits the size of the window.
struct ArticleScreen: View {
    let reader: Reader

    var body: some View {
        // It is still visible while it leaves the screen.
        if let article = reader.lastArticle { OpenArticle(article: article, reader: reader) }
    }
}

/// The article with a column beside it, or with the panel below it where there is no column.
///
/// Neither changes the width of the article when the reader opens the comments, so its lines stay as they are. On a small
/// screen, the panel is in front of the article.
///
/// The article is the same view in all of these layouts. The system shows the web page of a new view in another size first,
/// and then the page loses its place.
private struct OpenArticle: View {
    let article: Article
    @Bindable var reader: Reader
    #if os(iOS)
    @State private var fold: CGRect?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    #if os(macOS)
    private let hasSheet = false

    var body: some View {
        columns
            .toolbar { PanelButtons(article: article, reader: reader) }
    }

    private var columns: some View {
        page
            .inspector(isPresented: $reader.hasColumn) {
                SideColumn(article: article, reader: reader)
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 480)
            }
    }
    #else
    private var isCompact: Bool { horizontalSizeClass == .compact }
    /// On its side, a phone has no room for a panel below the article.
    private var hasSheet: Bool { isCompact || verticalSizeClass == .compact && !reader.hasColumn }

    var body: some View {
        columns
            .toolbar {
                if isCompact {
                    CompactButtons(article: article, reader: reader)
                } else {
                    PanelButtons(article: article, reader: reader)
                }
            }
            .toolbarVisibility(.hidden, for: .tabBar)
            .modifier(HeaderMinimization(isAllowed: isCompact))
    }

    // The glass of an inspector turns gray beside a white page.
    private var columns: some View {
        SideBySide(fold: fold) {
            page
            if reader.hasColumn, !isCompact {
                SideColumn(article: article, reader: reader)
                    .overlay(alignment: .leading) {
                        // Without a stack around it, the line would be horizontal.
                        if fold == nil { HStack { Divider() }.ignoresSafeArea() }
                    }
                    .transition(.move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .background(.paper)
        .animation(reducesMotion ? nil : .slide, value: reader.hasColumn)
        .modifier(FoldObserver(fold: $fold))
    }
    #endif

    private var page: some View {
        let hasPanelBelow = reader.isPanelOpen && !reader.hasColumn && !hasSheet
        return VStack(spacing: 0) {
            ArticleView(article: article)
                .id(article)
                #if os(iOS)
                .modifier(CompactReading(article: article, reader: reader, isEnabled: isCompact))
                .modifier(ArticlePanelSheet(article: article, reader: reader, isEnabled: hasSheet))
                // By itself, a web page leaves a gap at the bottom of an iPad window that does not fill the screen.
                .ignoresSafeArea(.container, edges: article.page == nil || hasPanelBelow || isCompact ? [] : .bottom)
                #endif
                .modifier(SingleResize(hasColumn: reader.hasColumn, hasPanelBelow: hasPanelBelow, fitsColumn: reader.fitsColumn))
            if hasPanelBelow {
                PanelColumn(article: article, reader: reader)
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.45 }
                    .overlay(alignment: .top) { Divider() }
                    .transition(.move(edge: .bottom))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reducesMotion ? nil : .slide, value: hasPanelBelow)
    }
}

/// Gives the article its new size in one step. In an animation, a web page would arrange itself about 20 times.
///
/// A column or a panel that arrives slides in front of the article first. One that leaves is in front of it, too.
private struct SingleResize: ViewModifier {
    let hasColumn: Bool
    let hasPanelBelow: Bool
    let fitsColumn: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func body(content: Content) -> some View {
        content
            // When the window itself has a new size, there is nothing to wait for.
            .transaction(value: fitsColumn) { $0.animation = nil }
            .transaction(value: [hasColumn, hasPanelBelow]) { transaction in
                let isCovered = hasColumn || hasPanelBelow
                transaction.animation = isCovered && !reducesMotion ? .linear(duration: 0.01).delay(Animation.slideDuration) : nil
            }
    }
}

extension Animation {
    fileprivate static let slideDuration = 0.3
    /// A column or a panel arrives or leaves.
    fileprivate static let slide = easeInOut(duration: slideDuration)
}

/// The other stories, with the comments or the summary in their place when they are open.
private struct SideColumn: View {
    let article: Article
    let reader: Reader

    var body: some View {
        ZStack {
            // They stay behind the panel, so that they are where they were when it closes.
            StoryColumn(store: reader.store(for: reader.feed), reader: reader)
                .disabled(reader.isPanelOpen)
                .accessibilityHidden(reader.isPanelOpen)
            if reader.isPanelOpen {
                PanelColumn(article: article, reader: reader)
                    .transition(.opacity)
            }
        }
        .background(.paper)
        .animation(.easeOut(duration: 0.15), value: reader.isPanelOpen)
    }
}

#if os(iOS)
/// Puts the column beside the article, or on the other side of a fold.
///
/// The `ArrangementView` of the system does the second. But it would be a new view around the article after each fold.
private struct SideBySide: Layout {
    let fold: CGRect?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, part) in zip(subviews, subviews.count > 1 ? parts(of: bounds) : [bounds]) {
            view.place(at: part.origin, proposal: ProposedViewSize(part.size))
        }
    }

    private func parts(of bounds: CGRect) -> [CGRect] {
        guard let fold = fold?.offsetBy(dx: bounds.minX, dy: bounds.minY) else {
            let (column, article) = bounds.divided(atDistance: min(380, bounds.width * 0.36), from: .maxXEdge)
            return [article, column]
        }
        let isUpright = fold.height > fold.width
        let article = bounds.divided(atDistance: isUpright ? fold.minX - bounds.minX : fold.minY - bounds.minY, from: isUpright ? .minXEdge : .minYEdge)
        let column = bounds.divided(atDistance: isUpright ? bounds.maxX - fold.maxX : bounds.maxY - fold.maxY, from: isUpright ? .maxXEdge : .maxYEdge)
        return [article.slice, column.slice]
    }
}

/// Can keep the title and the buttons in place. On an iPhone Duo they leave while something scrolls, even if it is not the
/// article but the comments beside it.
private struct HeaderMinimization: ViewModifier {
    let isAllowed: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.toolbarMinimizationBehavior(isAllowed ? .automatic : .never, for: .navigationBar)
        } else {
            content
        }
    }
}
#endif
