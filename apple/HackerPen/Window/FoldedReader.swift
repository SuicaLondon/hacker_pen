#if os(iOS)
import HackerPenKit
import SwiftUI

/// The article on one side of the fold and its comments or summary on the other, while an iPhone Duo is half open.
@available(iOS 27.1, *)
struct FoldedReader: View {
    let article: Article
    let reader: Reader

    var body: some View {
        ArrangementView {
            NavigationStack {
                ArticleView(article: article)
                    .toolbar { ArticleActions(article: article, reader: reader) }
                    .modifier(PermanentHeader())
            }
        } secondary: {
            PanelScreen(article: article, reader: reader)
        }
        .arrangementViewStyle(.split)
        .onAppear { reader.room = .twoColumns }
    }
}

/// Tells whether the screen is folded somewhere inside the window.
struct FoldObserver: ViewModifier {
    @Binding var isFolded: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onGeometryChange(for: Bool.self) { geometry in
                // With two apps side by side, the fold is at the edge of both.
                let middle = CGRect(origin: .zero, size: geometry.size)
                    .insetBy(dx: geometry.size.width / 4, dy: geometry.size.height / 4)
                return geometry.reservedRegions(kind: .division).contains { region in
                    middle.contains(CGPoint(x: region.frame.midX, y: region.frame.midY))
                }
            } action: { isFolded = $0 }
        } else {
            content
        }
    }
}
#endif
