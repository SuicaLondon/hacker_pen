public import Observation

/// A comment on screen, with its translation.
@MainActor
@Observable
public final class CommentModel: Identifiable {
    public nonisolated let comment: Comment
    public nonisolated var id: Int { comment.id }
    /// 0 for a comment on the story itself, 1 for a reply to it, and so on.
    public let depth: Int
    /// Direct replies that are part of the discussion.
    public internal(set) var replyCount = 0
    /// Whether no reply follows. The next comment, if there is one, starts another thread.
    public internal(set) var endsThread = true

    public let translation: AIAnswer
    /// Whether the reader wants to see the translation once there is one.
    public internal(set) var prefersTranslation: Bool
    /// The same for the replies below.
    public internal(set) var prefersTranslatedReplies: Bool
    /// What the reader has chosen for the discussion or the thread around the comment.
    private var surroundingChoice: Bool

    init(_ entry: ThreadedComment, isTranslated: Bool, assistant: AIAssistant, settings: AISettings) {
        comment = entry.comment
        depth = entry.depth
        prefersTranslation = isTranslated
        prefersTranslatedReplies = isTranslated
        surroundingChoice = isTranslated

        let text = entry.comment.text.plainText
        translation = AIAnswer(settings: settings) { try await assistant.translation(of: text, using: $0) }
    }

    /// Whether a newer version of the comment looks the same.
    func shows(_ entry: ThreadedComment) -> Bool {
        entry.comment.text == comment.text && entry.depth == depth
    }

    /// The translation to show now. `nil` while the original is shown.
    public var visibleTranslation: String? {
        guard prefersTranslation, case .ready(let text) = translation.state else { return nil }
        return text
    }

    /// Whether the comment waits until the reader sees it, because every translation costs money.
    public var needsTranslation: Bool {
        prefersTranslation && translation.state == .notRequested
    }

    /// Whether the reader has chosen something else for this comment than for the ones around it.
    public var isException: Bool { prefersTranslation != surroundingChoice }

    /// Adopts a choice for the discussion or the thread. It also covers the replies, and what was chosen before it.
    func follow(isTranslated: Bool) {
        if isTranslated { translation.forgetFailure() }
        surroundingChoice = isTranslated
        prefersTranslation = isTranslated
        prefersTranslatedReplies = isTranslated
    }

    /// Keeps only what is already translated.
    func stopWaiting() {
        let hasTranslation = visibleTranslation != nil
        follow(isTranslated: false)
        prefersTranslation = hasTranslation
    }
}
