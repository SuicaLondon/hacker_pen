import HackerPenKit
import SwiftUI

/// The open article: its web page, or its text when it has no link.
struct ArticleView: View {
    let article: Article

    var body: some View {
        content
            .modifier(ArticleTitle(story: article.story))
            // Web pages have any color, and the title has to stay readable in front of them.
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.paper, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            #else
            .toolbarBackground(.paper, for: .windowToolbar)
            .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
            #endif
    }

    @ViewBuilder private var content: some View {
        if let page = article.page {
            WebPageView(page: page, story: article.story)
        } else {
            TextPostView(article: article)
        }
    }
}

/// The title of the story, and its facts below.
struct ArticleTitle: ViewModifier {
    let story: Story

    func body(content: Content) -> some View {
        content
            .navigationTitle(story.displayTitle)
            .navigationSubtitle(story.facts)
    }
}

extension Story {
    /// Where the story comes from, its points, its author and its age.
    var facts: Text {
        let source = host ?? "Hacker News"
        return Text("\(source) · \(score) pts · \(displayAuthor) · \(RelativeTime(from: date).label)")
    }
}
