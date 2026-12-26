import HackerPenKit
import SwiftUI

/// A comment with its translation, its author and a menu, as a part of its thread.
struct CommentRow: View {
    let comment: CommentModel
    let article: Article
    @State private var isOnScreen = false
    @Environment(Reader.self) private var reader
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let isSeen = isOnScreen && scenePhase == .active && !reader.isCovered
        VStack(alignment: .leading, spacing: 0) {
            CommentHeader(comment: comment, article: article)
            CommentText(comment: comment)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ThreadIndentation(depth: comment.depth))
        .modifier(ThreadBlock(startsThread: comment.depth == 0, endsThread: comment.endsThread))
        // A larger part of a very long comment never fits on the screen.
        .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
        .task(id: isSeen && comment.needsTranslation) {
            guard isSeen, comment.needsTranslation else { return }
            // Comments that only pass by cost nothing.
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            article.translateSeen(comment)
        }
    }
}

private struct CommentHeader: View {
    let comment: CommentModel
    let article: Article

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            // Long names and large text need two lines.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    author
                    CommentDetails(comment: comment, article: article)
                }
                VStack(alignment: .leading, spacing: 0) {
                    author
                    CommentDetails(comment: comment, article: article)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CommentMenu(comment: comment, article: article)
        }
    }

    /// For VoiceOver, this is a heading that also tells how deep a reply is.
    private var author: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            AuthorButton(author: comment.comment.author, name: comment.comment.displayAuthor)
                .accessibilityValue("Level \(comment.depth + 1)")
                .accessibilityAddTraits(.isHeader)
            if let author = comment.comment.author, author == article.story.author {
                StoryAuthorMark()
            }
        }
    }
}

extension View {
    /// Room for a finger around one line of text. Most of it is above, where the space between two comments is, so that the
    /// text below stays close to its author.
    fileprivate func commentHeaderTarget() -> some View {
        padding(.top, 18)
            .padding(.bottom, 6)
            .contentShape(.rect)
    }
}

private struct AuthorButton: View {
    let author: String?
    let name: String
    @Environment(Reader.self) private var reader

    var body: some View {
        Button {
            reader.profileID = author
        } label: {
            Text(name)
                .font(.name)
                .foregroundStyle(author == nil ? .inkMuted : .ink)
                .commentHeaderTarget()
                // Short names are hard to hit.
                .padding(.horizontal, Spacing.medium)
                .contentShape(.rect)
                .padding(.horizontal, -Spacing.medium)
        }
        .buttonStyle(.words)
        .disabled(author == nil)
        .accessibilityHint("Opens the profile")
    }
}

/// Marks comments by the person who posted the story, with the letters that Hacker News readers use for it.
private struct StoryAuthorMark: View {
    var body: some View {
        Text("OP", comment: "Short for “original poster”, beside a comment by the author of the story.")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.brand)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.highlight, in: .rect(cornerRadius: 4))
            .accessibilityLabel("Author of the story")
    }
}

/// The age and the number of replies. A translation that is on its way takes their place, so that nothing below moves.
private struct CommentDetails: View {
    let comment: CommentModel
    let article: Article

    var body: some View {
        HStack(spacing: Spacing.small) {
            if comment.prefersTranslation, comment.translation.state == .loading {
                Text("Translating…")
            } else if comment.prefersTranslation, case .failed = comment.translation.state {
                Text("Not translated")
                link("Try again", isTranslated: true)
            } else {
                facts
                if comment.isException, comment.visibleTranslation != nil {
                    link("Show original", isTranslated: false)
                } else if comment.isException, !comment.prefersTranslation {
                    link("Show translation", isTranslated: true)
                }
            }
        }
        .font(.detail)
        .foregroundStyle(.inkMuted)
    }

    private var facts: some View {
        let time = RelativeTime(from: comment.comment.date)
        let replies: LocalizedStringResource = "\(comment.replyCount) replies"
        // While the discussion loads, the number would grow in front of the reader.
        let hidesReplies = comment.replyCount == 0 || article.commentsPhase == .loading
        return Text(hidesReplies ? "\(time.label)" : "\(time.label) · \(replies)")
            .accessibilityLabel(hidesReplies ? "\(time.spokenLabel)" : "\(time.spokenLabel), \(replies)")
    }

    private func link(_ title: LocalizedStringKey, isTranslated: Bool) -> some View {
        Button {
            article.setTranslated(isTranslated, comment)
        } label: {
            Text(title)
                .foregroundStyle(.brand)
                .commentHeaderTarget()
        }
        .buttonStyle(.words)
    }
}

private struct CommentMenu: View {
    let comment: CommentModel
    let article: Article
    @Environment(Reader.self) private var reader

    var body: some View {
        Menu {
            Section {
                Button(comment.prefersTranslation ? "Show original" : "Translate", systemImage: "translate") {
                    article.setTranslated(!comment.prefersTranslation, comment)
                }
                if comment.replyCount > 0 {
                    Button(
                        comment.prefersTranslatedReplies ? "Show original replies" : "Translate replies",
                        systemImage: "bubble.left.and.text.bubble.right"
                    ) {
                        Task { await article.setTranslated(!comment.prefersTranslatedReplies, for: .replies(comment)) }
                    }
                }
            }
            Section {
                Button("Copy", systemImage: "doc.on.doc") {
                    copyToPasteboard(comment.visibleTranslation ?? comment.comment.text.plainText)
                }
                if let author = comment.comment.author {
                    Button("Show profile", systemImage: "person.crop.circle") { reader.profileID = author }
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .font(.name)
                .foregroundStyle(.inkMuted)
                // The symbol is in line with the text on the right.
                .frame(minWidth: minimumTargetSize, alignment: .trailing)
                .commentHeaderTarget()
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
    }
}

extension Article {
    /// Switches one comment and tells VoiceOver, because the text is not where the button is.
    fileprivate func setTranslated(_ isTranslated: Bool, _ comment: CommentModel) {
        Task {
            await setTranslated(isTranslated, for: .comment(comment))
            guard translationFailure == nil else { return }
            announce(comment.visibleTranslation == nil ? "Showing the original" : "Showing the translation")
        }
    }
}

private struct CommentText: View {
    let comment: CommentModel
    @Environment(AISettings.self) private var settings

    var body: some View {
        Group {
            if let translation = comment.visibleTranslation {
                switch settings.display {
                case .replaceOriginal:
                    TranslatedText(text: translation)
                case .paragraphPairs:
                    ParagraphPairs(original: comment.comment.text, translation: translation)
                }
            } else {
                RichTextView(text: comment.comment.text)
            }
        }
        .font(.reading)
        .lineSpacing(3)
        .foregroundStyle(.ink)
    }
}

/// Every paragraph followed by its translation. When they do not match one to one, all of the original comes first.
private struct ParagraphPairs: View {
    let original: RichText
    let translation: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            if let pairs = original.paired(with: translation) {
                ForEach(pairs, id: \.original.id) { pair in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        RichTextBlockView(content: pair.original.content)
                            .foregroundStyle(.inkMuted)
                        TranslatedText(text: pair.translation)
                    }
                }
            } else {
                RichTextView(text: original)
                    .foregroundStyle(.inkMuted)
                TranslatedText(text: translation)
            }
        }
    }
}

private struct TranslatedText: View {
    let text: String
    @Environment(AISettings.self) private var settings

    var body: some View {
        Text(text)
            .textSelection(.enabled)
            .typesetting(for: settings.language)
    }
}
