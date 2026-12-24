public import Observation

/// What one window shows: a feed, at most one article, and the panel with its comments and summary.
@MainActor
@Observable
public final class Reader {
    public enum Panel: Hashable, CaseIterable, Sendable {
        case comments
        case summary
    }

    public var feed = Feed.top
    public private(set) var article: Article?
    public private(set) var panel = Panel.comments
    public var isPanelOpen = false
    /// Whether the stories stay visible beside an article, where there is room for both.
    public var isNewsVisible = true

    @ObservationIgnored private let services: Services
    @ObservationIgnored private let stores: [Feed: FeedStore]

    public init(services: Services) {
        self.services = services
        stores = Dictionary(uniqueKeysWithValues: Feed.allCases.map {
            ($0, FeedStore(feed: $0, client: services.hackerNews))
        })
    }

    public func store(for feed: Feed) -> FeedStore {
        stores[feed]!
    }

    /// Shows a story. The panel stays as it is, but a new summary waits until the reader asks for it.
    public func open(_ story: Story) {
        guard article?.id != story.id else { return }
        article = Article(
            story: story,
            client: services.hackerNews,
            assistant: services.assistant,
            settings: services.settings
        )
    }

    public func closeArticle() {
        article = nil
        isPanelOpen = false
        panel = .comments
        isNewsVisible = true
    }

    /// Opens the panel at the reader's request. This is the only thing that starts a summary by itself.
    public func show(_ panel: Panel) {
        guard let article else { return }
        self.panel = panel
        isPanelOpen = true
        if panel == .summary, let summary = article.summary, summary.state == .notRequested {
            Task { await summary.generate() }
        }
    }

    /// Closes the panel first, and the article next.
    public func goBack() {
        if isPanelOpen {
            isPanelOpen = false
        } else {
            closeArticle()
        }
    }
}
