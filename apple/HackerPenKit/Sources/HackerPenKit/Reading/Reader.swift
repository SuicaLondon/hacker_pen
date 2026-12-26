public import CoreGraphics
public import Observation

/// What one window shows: a feed, at most one article, and the panel with its comments or its summary.
@MainActor
@Observable
public final class Reader {
    public enum Panel: Sendable {
        case comments
        case summary
    }

    /// Another feed starts with its front page.
    public var feed = Feed.top {
        didSet {
            guard feed != oldValue else { return }
            closeArticle()
            updateNews()
        }
    }
    public private(set) var article: Article?
    private var chosenPanel = Panel.comments
    /// The author of a comment whose profile is open.
    public var profileID: String?
    /// Whether the settings are in front of everything else. On the Mac they have their own window.
    public var showsSettings = false
    /// Whether the settings or a profile are in front of the stories, the article and the panel.
    public var isCovered: Bool { showsSettings || profileID != nil }
    /// Whether there is room for a column beside an article. Set by the layout when the window changes its size.
    public var fitsColumn = false
    /// Whether the reader wants that column, as far as there is room for it.
    private var keepsColumn = true
    private var keepsPanel = false
    /// Comes back when the reader opens the same story again, so that a mistake costs nothing.
    @ObservationIgnored private var closedArticle: Article?
    @ObservationIgnored private var isUpdateDue = false

    private let services: Services
    private let stores: [Feed: FeedStore]

    public init(services: Services) {
        self.services = services
        stores = Dictionary(uniqueKeysWithValues: Feed.allCases.map {
            ($0, FeedStore(feed: $0, client: services.hackerNews, archive: services.archive, previews: services.previews))
        })
    }

    public var hackerNews: HackerNewsClient { services.hackerNews }

    public func store(for feed: Feed) -> FeedStore {
        stores[feed]!
    }

    /// Makes sure that there are stories to show, and that they are not too old.
    ///
    /// Behind an article, this waits until the reader closes it. The column beside it shows the same stories.
    public func updateNews() {
        isUpdateDue = article != nil
        if !isUpdateDue { store(for: feed).update() }
    }

    /// Whether an article is in front of the stories of a feed, for its navigation.
    public subscript(hasArticleIn feed: Feed) -> Bool {
        get { feed == self.feed && article != nil }
        set { if !newValue, feed == self.feed { closeArticle() } }
    }

    /// The open article, or the last one while it leaves the screen.
    public var lastArticle: Article? { article ?? closedArticle }

    /// Shows a story. The panel stays as it is, but a new summary waits until the reader asks for it.
    public func open(_ story: Story) {
        guard article?.id != story.id else { return }
        let store = store(for: feed)
        if store.stopUpdate() { isUpdateDue = true }
        // The story after the last one has to be there when the reader wants to go on.
        if story.id == store.stories.last?.id { store.loadNextPage() }
        article?.pause()
        profileID = nil
        if let closedArticle, closedArticle.id == story.id {
            closedArticle.resume()
            article = closedArticle
        } else {
            article = Article(
                story: story,
                client: services.hackerNews,
                assistant: services.assistant,
                settings: services.settings
            )
        }
        closedArticle = nil
    }

    public func closeArticle() {
        guard let article else { return }
        article.pause()
        closedArticle = article
        self.article = nil
        profileID = nil
        keepsPanel = false
        chosenPanel = .comments
        if isUpdateDue { updateNews() }
    }

    /// The story before (-1) or after (1) the open one, in the order of the feed.
    public func neighbor(_ distance: Int) -> Story? {
        let stories = store(for: feed).stories
        guard let index = stories.firstIndex(where: { $0.id == article?.id }), stories.indices.contains(index + distance)
        else { return nil }
        return stories[index + distance]
    }

    /// What the panel shows. A post without a page has no summary, so its comments are in that place.
    public var panel: Panel { article?.summary == nil ? .comments : chosenPanel }

    /// Whether the comments or the summary are visible. They belong to an article, so there is no panel without one.
    public var isPanelOpen: Bool {
        get { article != nil && keepsPanel }
        set {
            keepsPanel = newValue && article != nil
            if !keepsPanel { profileID = nil }
        }
    }

    /// Whether a certain panel is visible, for the buttons that open and close it.
    public subscript(isOpen panel: Panel) -> Bool {
        get { isPanelOpen && self.panel == panel }
        set { if newValue { show(panel) } else { isPanelOpen = false } }
    }

    /// Whether there is a column beside the article.
    ///
    /// It shows the other stories, and the panel in their place. So the article keeps its width when the panel opens. Without
    /// the column, the panel is below the article, for the same reason.
    public var hasColumn: Bool {
        get { fitsColumn && keepsColumn }
        set {
            // The Mac also reports a column that is gone because there is no room, or because its article is closed. It has
            // to come back with the room, and with the next article.
            guard article != nil, newValue != hasColumn else { return }
            keepsColumn = newValue
            if !newValue { isPanelOpen = false }
        }
    }

    /// Whether the other stories are visible. Setting it has no effect without an article, because there is nothing else to
    /// show.
    public var showsNews: Bool {
        get { article == nil || hasColumn && !isPanelOpen }
        set {
            guard article != nil, newValue != showsNews else { return }
            if !newValue {
                keepsColumn = false
            } else if fitsColumn {
                keepsColumn = true
                isPanelOpen = false
            } else {
                closeArticle()
            }
        }
    }

    /// Opens the panel. This also starts a summary that was never requested, because the reader asked to see it.
    public func show(_ panel: Panel) {
        guard let article else { return }
        chosenPanel = panel
        isPanelOpen = true
        if panel == .summary, article.summary?.state == .notRequested {
            Task { await article.generateSummary() }
        }
    }

    /// Closes what was opened last: a profile, then the panel, then the article.
    public func goBack() {
        if profileID != nil {
            profileID = nil
        } else if isPanelOpen {
            isPanelOpen = false
        } else {
            closeArticle()
        }
    }
}

extension Reader {
    /// Whether there is room for a column beside an article, and still enough width for most web pages.
    ///
    /// - Parameter size: The size of the window, without its sidebar.
    public nonisolated static func fitsColumn(in size: CGSize) -> Bool {
        // A low window has no room for a panel below the article, so a little less width is enough.
        size.width >= (size.height < 500 ? 760 : 960)
    }
}
