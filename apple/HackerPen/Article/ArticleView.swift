import HackerPenKit
import SwiftUI

/// The open article: its web page, or its text when it has no link.
struct ArticleView: View {
    let article: Article

    var body: some View {
        content
            .modifier(ArticleTitle(story: article.story))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // Web pages have any color, and the title has to stay readable in front of them.
            .toolbarBackground(.paper, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            #endif
    }

    @ViewBuilder private var content: some View {
        if let page = article.page {
            WebPageView(page: page)
        } else {
            TextPostView(article: article)
        }
    }
}

/// The title of the story, where it comes from, its points, its author and its age.
struct ArticleTitle: ViewModifier {
    let story: Story

    func body(content: Content) -> some View {
        let source = story.host ?? "Hacker News"
        let time = RelativeTime(from: story.date).label
        content
            .navigationTitle(story.displayTitle)
            .navigationSubtitle("\(source) · \(story.score) pts · \(story.displayAuthor) · \(time)")
    }
}
