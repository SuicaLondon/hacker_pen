public import Observation

/// What one window shows: a feed, at most one article, and the panel with its comments and summary.
@MainActor
@Observable
public final class Reader {
    public enum Panel: Sendable {
        case comments
        case summary
    }

    /// How much fits in the window side by side.
    public enum Room: Comparable, Sendable {
        case oneColumn
        /// The stories and the article, or the article and the panel.
        case twoColumns
        case threeColumns
    }

    public var feed: Feed {
        get { chosenFeed }
        // Every feed has its own list, and the one in the window has to stay while its size changes.
        set { if !isNewsResizing { chosenFeed = newValue } }
    }
    public private(set) var article: Article?
    public private(set) var panel = Panel.comments
    /// The author of a comment whose profile is open.
    public var profileID: String?
    /// Whether the settings are in front of everything else. On the Mac they have their own window.
    public var showsSettings = false
    /// Whether the settings or a profile are in front of the stories, the article and the panel.
    public var isCovered: Bool { showsSettings || profileID != nil }
    /// Set by the layout when the window changes its size.
    public var room = Room.threeColumns {
        didSet {
            // Hidden stories come back when there is room for them again.
            if room == .oneColumn { keepsNews = true }
        }
    }
    /// Set by the layout while the column with the stories changes its size. Its list has to stay in the window then.
    public var isNewsResizing = false
    private var chosenFeed = Feed.top
    /// Whether the stories stay beside an article, as far as there is room for them.
    private var keepsNews = true
    private var keepsPanel = false
    /// Comes back when the reader opens the same story again, so that a mistake costs nothing.
    @ObservationIgnored private var closedArticle: Article?

    private let services: Services
    private let stores: [Feed: FeedStore]

    public init(services: Services) {
        self.services = services
        stores = Dictionary(uniqueKeysWithValues: Feed.allCases.map {
            ($0, FeedStore(feed: $0, client: services.hackerNews))
        })
    }

    public var hackerNews: HackerNewsClient { services.hackerNews }

    public func store(for feed: Feed) -> FeedStore {
        stores[feed]!
    }

    /// The open story, for the selection of a list. Selecting another story opens it.
    public var selectedStoryID: Story.ID? {
        get { article?.id }
        set {
            // A list also reports that nothing is selected, for example while it reloads. That closes nothing.
            guard let story = store(for: feed).stories.first(where: { $0.id == newValue }) else { return }
            open(story)
        }
    }

    /// The open article, for a layout where every feed has its own navigation. Setting `nil` closes it.
    public subscript(articleIn feed: Feed) -> Article? {
        get { feed == self.feed ? article : nil }
        set { if newValue == nil, feed == self.feed { closeArticle() } }
    }

    /// Shows a story. The panel stays as it is, but a new summary waits until the reader asks for it.
    func open(_ story: Story) {
        guard article?.id != story.id else { return }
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
        panel = .comments
        keepsNews = true
    }

    /// Whether the comments or the summary are visible. They belong to an article, so there is no panel without one.
    public var isPanelOpen: Bool {
        get { article != nil && keepsPanel }
        set {
            keepsPanel = newValue && article != nil
            if !keepsPanel { profileID = nil }
        }
    }

    /// Whether the stories are visible.
    public var showsNews: Bool {
        guard article != nil else { return true }
        return switch room {
        case .oneColumn: false
        case .twoColumns: keepsNews && !isPanelOpen
        case .threeColumns: keepsNews
        }
    }

    /// Shows or hides the stories. Where they do not fit, the panel or the article makes room for them.
    public func toggleNews() {
        guard article != nil else { return }
        if room == .oneColumn {
            closeArticle()
        } else {
            keepsNews = !showsNews
            if keepsNews, room == .twoColumns { isPanelOpen = false }
        }
    }

    /// Opens the panel. This also starts a summary that was never requested, because the reader asked to see it.
    public func show(_ panel: Panel) {
        guard let article else { return }
        self.panel = panel
        isPanelOpen = true
        if panel == .summary, article.summary?.state == .notRequested {
            Task { await article.generateSummary() }
        }
    }

    /// The panel, for a control that switches between them. Selecting one has the same effect as `show(_:)`.
    public var selectedPanel: Panel {
        get { panel }
        set { show(newValue) }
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
