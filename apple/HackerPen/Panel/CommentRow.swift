import HackerPenKit
import SwiftUI

/// A comment, its translation, and the controls for both.
struct CommentRow: View {
    let comment: CommentModel
    let article: Article

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CommentHeader(comment: comment)
            CommentText(comment: comment)
            if case .failed(let failure) = comment.translation.state {
                Text(failure.message)
                    .font(.footnote)
                    .foregroundStyle(.danger)
                    .padding(.top, Spacing.small)
            }
            if comment.replyCount > 0 {
                TranslateRepliesButton(comment: comment, article: article)
            }
        }
        .padding(.bottom, comment.replyCount > 0 ? Spacing.xSmall : Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ThreadIndentation(depth: comment.depth))
    }
}

private struct CommentHeader: View {
    let comment: CommentModel

    var body: some View {
        // Long names and large text need two lines.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.small) {
                author
                CommentFacts(comment: comment)
            }
            VStack(alignment: .leading, spacing: 0) {
                author
                HStack(spacing: Spacing.small) { CommentFacts(comment: comment) }
            }
        }
        .buttonStyle(.plain)
    }

    /// For VoiceOver, this is a heading that also tells how deep a reply is.
    private var author: some View {
        AuthorButton(author: comment.comment.author, name: comment.comment.displayAuthor)
            .accessibilityValue("Level \(comment.depth + 1)")
            .accessibilityAddTraits(.isHeader)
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
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink)
                .frame(minHeight: minimumTargetSize)
                // Short names are hard to hit.
                .padding(.horizontal, Spacing.medium)
                .contentShape(.rect)
                .padding(.horizontal, -Spacing.medium)
        }
        .disabled(author == nil)
        .accessibilityHint("Opens the profile")
    }
}

/// The age, the number of replies and the button for a translation. Needs a horizontal stack around it.
private struct CommentFacts: View {
    let comment: CommentModel

    var body: some View {
        let time = RelativeTime(from: comment.comment.date)
        Text(time.label)
            .font(.metadata)
            .foregroundStyle(.inkMuted)
            .accessibilityLabel(time.spokenLabel)
        Spacer(minLength: 0)
        if comment.replyCount > 0 {
            Label("\(comment.replyCount)", systemImage: "bubble")
                .labelStyle(.titleAndIcon)
                .font(.metadata)
                .foregroundStyle(.inkMuted)
                .fixedSize()
                .accessibilityLabel("\(comment.replyCount) replies")
        }
        TranslateButton(comment: comment)
    }
}

private struct TranslateButton: View {
    let comment: CommentModel

    var body: some View {
        let showsTranslation = comment.visibleTranslation != nil
        Button {
            Task {
                await comment.toggleTranslation()
                announceResult()
            }
        } label: {
            Label(showsTranslation ? "Show original" : "Translate comment", systemImage: symbol)
                .labelStyle(.iconOnly)
                .foregroundStyle(tint)
                .spinner("Translating", when: isLoading)
                .frame(minWidth: minimumTargetSize, minHeight: minimumTargetSize)
                .contentShape(.rect)
        }
        .disabled(isLoading)
        .help(showsTranslation ? "Show original" : "Translate comment")
    }

    private var isLoading: Bool { comment.translation.state == .loading }

    private func announceResult() {
        switch comment.translation.state {
        case .ready: announce(comment.visibleTranslation == nil ? "Showing the original" : "Showing the translation")
        case .failed(let failure): announce(failure.message)
        case .notRequested, .loading: break
        }
    }

    private var symbol: String {
        if comment.visibleTranslation != nil { return "arrow.uturn.backward" }
        if case .failed = comment.translation.state { return "exclamationmark.circle" }
        return "translate"
    }

    private var tint: Color {
        switch comment.translation.state {
        case .ready: .brand
        case .failed: .danger
        case .notRequested, .loading: .inkMuted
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
        .font(.callout)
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

private struct TranslateRepliesButton: View {
    let comment: CommentModel
    let article: Article

    var body: some View {
        let isTranslating = comment.isTranslatingReplies
        Button {
            Task {
                let failure = await article.translateReplies(to: comment)
                announce(failure?.message ?? "Finished translating the replies")
            }
        } label: {
            Label {
                Text("Translate replies")
            } icon: {
                Image(systemName: "translate")
                    .spinner("Translating", when: isTranslating)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.brand)
            .frame(minHeight: minimumTargetSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isTranslating)
    }
}

/// Moves replies to the right and connects them to their thread with lines.
private struct ThreadIndentation: ViewModifier {
    /// Deeper replies stay at this level, so that their text keeps a readable width on a phone.
    private static let maximumLevel = 8
    private static let step: CGFloat = 12

    let depth: Int

    func body(content: Content) -> some View {
        let level = min(depth, Self.maximumLevel)
        content
            .padding(.leading, CGFloat(level) * Self.step)
            .background(alignment: .leading) {
                HStack(spacing: Self.step - 1) {
                    ForEach(0..<level, id: \.self) { index in
                        Rectangle()
                            .fill(index == level - 1 ? .brand.opacity(0.6) : Color.rule)
                            .frame(width: 1)
                    }
                }
            }
            .overlay(alignment: .top) {
                if depth == 0 {
                    Rectangle().fill(.rule).frame(height: 1)
                }
            }
    }
}
