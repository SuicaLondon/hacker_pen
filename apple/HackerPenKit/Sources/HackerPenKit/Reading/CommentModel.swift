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

    public let translation: AIAnswer
    /// Whether the reader wants to see the translation once there is one.
    private(set) var prefersTranslation = false

    /// The settings revision for which the replies are being translated.
    var repliesRevision: Int?
    private let settings: AISettings

    init(_ entry: ThreadedComment, assistant: AIAssistant, settings: AISettings) {
        comment = entry.comment
        depth = entry.depth
        self.settings = settings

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

    public var isTranslatingReplies: Bool {
        repliesRevision == settings.revision
    }

    /// Switches between the original and the translation, which is requested the first time.
    public func toggleTranslation() async {
        switch translation.state {
        case .loading: return
        case .ready: prefersTranslation.toggle()
        case .notRequested, .failed: await translate()
        }
    }

    /// Requests the translation. The original stays visible until it arrives.
    func translate() async {
        prefersTranslation = true
        await translation.generate()
    }
}
