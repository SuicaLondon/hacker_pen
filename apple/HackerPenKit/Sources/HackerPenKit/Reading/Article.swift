public import Observation

/// A story that the reader has opened, with its discussion and summary.
@MainActor
@Observable
public final class Article: Identifiable {
    public enum CommentsPhase: Hashable, Sendable {
        case loading
        case loaded
        case failed(RequestFailure)
    }

    private static let maximumConcurrentTranslations = 6

    public nonisolated let id: Int
    /// The newest version of the story. It starts as the one from the feed.
    public private(set) var story: Story
    /// In reading order. New comments are only added at the end while they load.
    public private(set) var comments: [CommentModel] = []
    public private(set) var commentsPhase = CommentsPhase.loading
    /// `nil` for a post that does not link to a web page.
    public let summary: AIAnswer?

    @ObservationIgnored private let client: HackerNewsClient
    @ObservationIgnored private let assistant: AIAssistant
    @ObservationIgnored private let settings: AISettings
    @ObservationIgnored private var commentsTask: Task<Void, Never>?

    init(story: Story, client: HackerNewsClient, assistant: AIAssistant, settings: AISettings) {
        id = story.id
        self.story = story
        self.client = client
        self.assistant = assistant
        self.settings = settings
        summary = story.url.map { url in
            AIAnswer(settings: settings) { try await assistant.summary(of: url, using: $0) }
        }
        loadComments(refresh: false)
    }

    deinit {
        commentsTask?.cancel()
    }

    /// Loads the discussion again. Comments that are already on screen stay until the new ones are complete.
    public func reloadComments() async {
        loadComments(refresh: true)
        await commentsTask?.value
    }

    /// Translates everything below `comment`, but not the comment itself.
    public func translateReplies(to comment: CommentModel) async {
        guard !comment.isTranslatingReplies else { return }
        let revision = settings.revision
        comment.repliesRevision = revision
        defer {
            if comment.repliesRevision == revision { comment.repliesRevision = nil }
        }

        var waiting = replies(below: comment).filter { reply in
            switch reply.translation.state {
            case .notRequested, .failed: true
            case .loading, .ready: false
            }
        }[...]
        await withTaskGroup { group in
            for reply in waiting.prefix(Self.maximumConcurrentTranslations) {
                group.addTask { await reply.translate() }
            }
            waiting = waiting.dropFirst(Self.maximumConcurrentTranslations)

            while await group.next() != nil {
                // Other settings withdraw the translations, so more of them would be wasted.
                guard settings.revision == revision, let reply = waiting.popFirst() else { continue }
                group.addTask { await reply.translate() }
            }
        }
    }

    private func replies(below comment: CommentModel) -> ArraySlice<CommentModel> {
        guard let index = comments.firstIndex(where: { $0.id == comment.id }) else { return [] }
        return comments[(index + 1)...].prefix { $0.depth > comment.depth }
    }

    private func loadComments(refresh: Bool) {
        commentsTask?.cancel()
        commentsPhase = .loading
        // The task must not keep a closed article alive, because closing it is what cancels the task.
        commentsTask = Task { [weak self, client, story] in
            do {
                let latest = try await client.story(story.id, refresh: refresh) ?? story
                guard let replacesComments = self?.begin(with: latest) else { return }

                var pending: [ThreadedComment] = []
                for try await batch in DiscussionLoader(client: client).batches(for: latest, refresh: refresh) {
                    if replacesComments {
                        pending += batch
                    } else {
                        self?.append(batch)
                    }
                }
                try Task.checkCancellation()
                self?.finish(replacingWith: replacesComments ? pending : nil)
            } catch {
                guard !Task.isCancelled else { return }
                self?.commentsPhase = .failed(RequestFailure(error))
            }
        }
    }

    /// Returns whether there are comments on screen that have to stay until the new ones are complete.
    private func begin(with latest: Story) -> Bool {
        story = latest
        return !comments.isEmpty
    }

    private func finish(replacingWith replacement: [ThreadedComment]?) {
        if let replacement {
            comments = []
            append(replacement)
        }
        commentsPhase = .loaded
    }

    private func append(_ batch: [ThreadedComment]) {
        var parents = Dictionary(uniqueKeysWithValues: comments.map { ($0.id, $0) })
        var added: [CommentModel] = []
        for entry in batch {
            let model = CommentModel(entry, assistant: assistant, settings: settings)
            parents[model.id] = model
            if let parentID = entry.parentID { parents[parentID]?.replyCount += 1 }
            added.append(model)
        }
        comments += added
    }
}
