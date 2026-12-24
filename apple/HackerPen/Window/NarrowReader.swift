#if os(macOS)
import HackerPenKit
import SwiftUI

/// One thing at a time, in a window of the Mac that is too narrow for columns.
struct NarrowReader: View {
    let reader: Reader

    var body: some View {
        // The list has to stay until the window has its new size.
        if let article = reader.article, !reader.isNewsResizing {
            ArticleOrPanel(article: article, reader: reader)
                .toolbar { ArticleActions(article: article, reader: reader) }
        } else {
            StoriesColumn(reader: reader)
        }
    }
}

private struct ArticleOrPanel: View {
    let article: Article
    let reader: Reader

    var body: some View {
        if reader.isPanelOpen {
            PanelColumn(article: article, reader: reader)
                .modifier(ArticleTitle(story: article.story))
        } else {
            ArticleView(article: article)
        }
    }
}
#endif
