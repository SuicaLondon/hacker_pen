public import Observation

/// A story that the reader has opened, with its web page, discussion and summary.
@MainActor
@Observable
public final class Article {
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
    /// Whether a complete discussion is loading again.
    public private(set) var isRefreshing = false
    /// Set when the last refresh failed. The earlier comments stay. The reader can dismiss it.
    public var refreshFailure: RequestFailure?
    /// The comment at the top of the list. It stays there when the panel closes or the layout changes.
    public var topCommentID: Comment.ID?
    /// The part at the top of a post that is shown as text.
    public var topParagraphID: RichText.Block.ID?
    /// `nil` for a post that does not link to a web page. Loads when it is first used.
    public var page: ArticlePage? {
        if usedPage == nil { usedPage = story.url.map { ArticlePage(url: $0) } }
        return usedPage
    }
    @ObservationIgnored private var usedPage: ArticlePage?
    /// `nil` for a post that does not link to a web page.
    public let summary: AIAnswer?
    /// The part of the summary at the top of the panel.
    public var topSummaryBlockID: Int?

    private let client: HackerNewsClient
    private let assistant: AIAssistant
    private let settings: AISettings
    @ObservationIgnored private var commentsTask: Task<Void, Never>?
    @ObservationIgnored private var isPaused = false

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

    /// Stops what would go on after the reader closed the article: videos, and translations that cost money.
    func pause() {
        isPaused = true
        usedPage?.pause()
    }

    /// Shows a closed article again. Everything is as it was, until there are newer comments.
    func resume() {
        isPaused = false
        // Starts again from the story, and not from the link that led nowhere.
        if usedPage?.failure != nil { usedPage = nil }
        if commentsPhase != .loading { loadComments(refresh: false) }
    }

    public func generateSummary() async {
        topSummaryBlockID = nil
        await summary?.generate()
    }

    /// Starts again with new data. Comments that are already on screen stay until the new ones are complete.
    public func refreshComments() async {
        loadComments(refresh: true)
        await commentsTask?.value
    }

    /// Continues after a failure, without asking again for the comments that arrived before it.
    public func retryComments() async {
        loadComments(refresh: false)
        await commentsTask?.value
    }

    /// Translates everything below `comment`, but not the comment itself.
    ///
    /// - Returns: Why a reply has no translation, if one failed.
    @discardableResult
    public func translateReplies(to comment: CommentModel) async -> AIFailure? {
        guard !comment.isTranslatingReplies else { return nil }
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
                // Nobody would see more of them after a change of the settings, or without the article or the comment.
                guard settings.revision == revision, !isPaused, comments.contains(where: { $0 === comment }),
                    let reply = waiting.popFirst()
                else { continue }
                group.addTask { await reply.translate() }
            }
        }
        // Otherwise it ended early, and the failure can be from an earlier try.
        guard waiting.isEmpty else { return nil }
        for case .failed(let failure) in replies(below: comment).map(\.translation.state) { return failure }
        return nil
    }

    private func replies(below comment: CommentModel) -> ArraySlice<CommentModel> {
        guard let index = comments.firstIndex(where: { $0.id == comment.id }) else { return [] }
        return comments[(index + 1)...].prefix { $0.depth > comment.depth }
    }

    private func loadComments(refresh: Bool) {
        commentsTask?.cancel()
        refreshFailure = nil
        isRefreshing = commentsPhase == .loaded
        if !isRefreshing { commentsPhase = .loading }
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
                self?.fail(with: RequestFailure(error))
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
            let earlier = Dictionary(uniqueKeysWithValues: comments.map { ($0.id, $0) })
            comments = []
            append(replacement, keeping: earlier)
        }
        isRefreshing = false
        commentsPhase = .loaded
    }

    private func fail(with failure: RequestFailure) {
        if isRefreshing {
            isRefreshing = false
            refreshFailure = failure
        } else {
            commentsPhase = .failed(failure)
        }
    }

    /// - Parameter earlier: Comments that were on screen before. Those that did not change keep their translation.
    private func append(_ batch: [ThreadedComment], keeping earlier: [Int: CommentModel] = [:]) {
        var parents = Dictionary(uniqueKeysWithValues: comments.map { ($0.id, $0) })
        var added: [CommentModel] = []
        for entry in batch {
            let model = if let same = earlier[entry.comment.id], same.shows(entry) {
                same
            } else {
                CommentModel(entry, assistant: assistant, settings: settings)
            }
            model.replyCount = 0
            parents[model.id] = model
            if let parentID = entry.parentID { parents[parentID]?.replyCount += 1 }
            added.append(model)
        }
        comments += added
    }
}

extension Article: Hashable {
    /// Two articles are never equal, even when they show the same story.
    public nonisolated static func == (lhs: Article, rhs: Article) -> Bool {
        lhs === rhs
    }

    public nonisolated func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}
