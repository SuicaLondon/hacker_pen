import HackerPenKit
import SwiftUI

/// The text of a story that does not link to a web page.
struct TextPostView: View {
    @Bindable var article: Article

    var body: some View {
        let story = article.story
        ScrollView {
            VStack(spacing: Spacing.large) {
                Text(story.displayTitle)
                    .font(.articleTitle)
                    .accessibilityAddTraits(.isHeader)
                    .readableWidth()
                if let text = story.text {
                    LazyVStack(spacing: Spacing.medium) {
                        ForEach(text.blocks) { block in
                            RichTextBlockView(content: block.content)
                                .readableWidth()
                        }
                    }
                    .scrollTargetLayout()
                    .font(.reading)
                    CopyButton(title: "Copy text", text: text.plainText)
                        .contentButtonStyle()
                        .readableWidth()
                } else {
                    Text("No story text available.")
                        .foregroundStyle(.inkMuted)
                        .readableWidth()
                }
            }
            .foregroundStyle(.ink)
            .lineSpacing(3)
            .padding(.vertical, Spacing.large)
        }
        .keepsPlace(at: $article.topParagraphID, first: story.text?.blocks.first?.id)
        .background(.paper)
    }
}
