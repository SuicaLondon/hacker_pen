import HackerPenKit
import SwiftUI

/// Hacker News text with its links, italics and code. Everything between two pieces of code can be selected together.
struct RichTextView: View {
    /// A blank line that is as high as the space between two views.
    private static let blankLine: AttributedString = {
        var line = AttributedString("\n\n")
        line.font = .system(size: 9)
        return line
    }()

    let text: RichText

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            ForEach(text.passages(separatedBy: Self.blankLine)) { passage in
                RichTextBlockView(content: passage.content)
            }
        }
    }
}

struct RichTextBlockView: View {
    let content: RichText.Block.Content

    var body: some View {
        switch content {
        case .paragraph(let text):
            Text(text)
                .textSelection(.enabled)
                .tint(.brand)
        case .code(let code):
            ScrollView(.horizontal) {
                Text(code)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .padding(Spacing.small)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .background(.surfaceMuted, in: .rect(cornerRadius: 4))
        }
    }
}

extension View {
    /// Chooses the shapes and line breaks for text that a model wrote in `language`.
    func typesetting(for language: TargetLanguage) -> some View {
        typesettingLanguage(Locale.Language(identifier: language.identifier))
    }
}
