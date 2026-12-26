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

    /// What a choice between the original and the translation is about.
    public enum TranslationScope {
        case discussion
        case replies(CommentModel)
        case comment(CommentModel)
    }

    private static let maximumConcurrentTranslations = 6
    /// After so many in a row, the next one would fail too.
    private static let maximumTranslationFailures = 3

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
    /// Whether the reader wants to see the whole discussion in their language.
    public private(set) var prefersTranslation = false
    /// Why the comments are not translated. The reader can dismiss it.
    public var translationFailure: AIFailure?

    private let client: HackerNewsClient
    private let assistant: AIAssistant
    private let settings: AISettings
    @ObservationIgnored private var commentsTask: Task<Void, Never>?
    @ObservationIgnored private var isPaused = false
    /// Comments that the reader has seen, and that wait for their translation.
    @ObservationIgnored private var seenComments: [CommentModel] = []
    @ObservationIgnored private var runningTranslations = 0
    @ObservationIgnored private var failedTranslationsInARow = 0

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
        seenComments = []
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

    /// Shows the translation or the original. A translation of one comment is requested at once, and that of many comments when
    /// the reader sees them.
    public func setTranslated(_ isTranslated: Bool, for scope: TranslationScope) async {
        translationFailure = isTranslated ? await settings.missingSetup() : nil
        guard translationFailure == nil else { return }
        failedTranslationsInARow = 0

        switch scope {
        case .discussion:
            prefersTranslation = isTranslated
            for comment in comments { comment.follow(isTranslated: isTranslated) }
        case .replies(let comment):
            comment.prefersTranslatedReplies = isTranslated
            for reply in replies(below: comment) { reply.follow(isTranslated: isTranslated) }
        case .comment(let comment):
            comment.prefersTranslation = isTranslated
            guard isTranslated, comment.visibleTranslation == nil else { return }
            await comment.translation.generate()
            if case .failed(let failure) = comment.translation.state { translationFailure = failure }
        }
    }

    /// Translates a comment that the reader has seen for a moment, if they want that.
    public func translateSeen(_ comment: CommentModel) {
        seenComments.append(comment)
        translateSeenComments()
    }

    private func translateSeenComments() {
        while runningTranslations < Self.maximumConcurrentTranslations, !seenComments.isEmpty {
            let comment = seenComments.removeFirst()
            guard comment.needsTranslation else { continue }
            runningTranslations += 1
            Task {
                await comment.translation.generate()
                runningTranslations -= 1
                checkTranslation(of: comment)
                translateSeenComments()
            }
        }
    }

    /// Stops before many more requests fail for the same reason.
    private func checkTranslation(of comment: CommentModel) {
        switch comment.translation.state {
        case .notRequested, .loading:
            break
        case .ready:
            failedTranslationsInARow = 0
        case .failed(let failure):
            failedTranslationsInARow += 1
            // The reader may have changed their mind in the meantime.
            guard comment.prefersTranslation, !isPaused,
                failure.needsSettings || failedTranslationsInARow >= Self.maximumTranslationFailures
            else { return }
            seenComments = []
            prefersTranslation = false
            for comment in comments { comment.stopWaiting() }
            translationFailure = failure
        }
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
        var previous = comments.last
        var added: [CommentModel] = []
        for entry in batch {
            let model = if let same = earlier[entry.comment.id], same.shows(entry) {
                same
            } else {
                CommentModel(
                    entry,
                    isTranslated: entry.parentID.flatMap { parents[$0]?.prefersTranslatedReplies } ?? prefersTranslation,
                    assistant: assistant,
                    settings: settings
                )
            }
            model.replyCount = 0
            model.endsThread = true
            previous?.endsThread = model.depth == 0
            previous = model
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
