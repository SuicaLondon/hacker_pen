public import Observation

/// The stories of one feed, loaded page by page.
@MainActor
@Observable
public final class FeedStore {
    public enum Phase: Hashable, Sendable {
        case idle
        case loading
        case loaded
        case failed(RequestFailure)
    }

    /// What follows the last loaded story.
    public enum NextPage: Hashable, Sendable {
        case none
        case available
        case loading
        case failed(RequestFailure)
    }

    private struct Page: Sendable {
        let stories: [Story]
        let remainingIDs: ArraySlice<Int>
    }

    private static let pageSize = 20

    public let feed: Feed
    public private(set) var phase = Phase.idle
    public private(set) var stories: [Story] = []
    public private(set) var nextPage = NextPage.none
    public private(set) var isRefreshing = false
    /// Set when the last refresh failed. The earlier stories stay. The reader can dismiss it.
    public var refreshFailure: RequestFailure?
    /// The first story on screen, so that a list can return to it after the layout changed.
    @ObservationIgnored public var topStoryID: Story.ID?

    private let client: HackerNewsClient
    @ObservationIgnored private var remainingIDs: ArraySlice<Int> = []
    @ObservationIgnored private var nextPageTask: Task<Void, Never>?

    init(feed: Feed, client: HackerNewsClient) {
        self.feed = feed
        self.client = client
    }

    /// Loads the first page, unless it is loaded or loading.
    public func load() async {
        switch phase {
        case .loading, .loaded: return
        case .idle, .failed: phase = .loading
        }
        do {
            show(try await firstPage(refresh: false))
        } catch {
            phase = .failed(RequestFailure(error))
        }
    }

    /// Starts again from the first page with new data. The stories on screen stay until it arrives.
    public func refresh() async {
        guard phase == .loaded else { return await load() }
        guard !isRefreshing else { return }
        isRefreshing = true
        refreshFailure = nil
        defer { isRefreshing = false }
        do {
            let page = try await firstPage(refresh: true)
            let isAtEnd = nextPage == .loading
            nextPageTask?.cancel()
            show(page)
            // The reader still waits at the end of the list, but now for the stories after these.
            if isAtEnd { loadNextPage() }
        } catch {
            refreshFailure = RequestFailure(error)
        }
    }

    /// Continues after the last story. Does nothing while a page is loading.
    public func loadNextPage() {
        switch nextPage {
        case .none, .loading: return
        case .available, .failed: nextPage = .loading
        }
        nextPageTask = Task {
            do {
                let page = try await page(from: remainingIDs, refresh: false)
                guard !Task.isCancelled else { return }
                stories += page.stories
                continueAfter(page)
            } catch {
                guard !Task.isCancelled else { return }
                nextPage = .failed(RequestFailure(error))
            }
        }
    }

    private func show(_ page: Page) {
        stories = page.stories
        continueAfter(page)
        phase = .loaded
    }

    private func continueAfter(_ page: Page) {
        remainingIDs = page.remainingIDs
        nextPage = remainingIDs.isEmpty ? .none : .available
    }

    private func firstPage(refresh: Bool) async throws -> Page {
        try await page(from: client.storyIDs(in: feed, refresh: refresh)[...], refresh: refresh)
    }

    private func page(from ids: ArraySlice<Int>, refresh: Bool) async throws -> Page {
        var remainingIDs = ids
        var stories: [Story] = []
        // Jobs and deleted stories are left out, which can empty a whole page.
        while stories.isEmpty, !remainingIDs.isEmpty {
            stories = try await client.stories(remainingIDs.prefix(Self.pageSize), refresh: refresh)
            remainingIDs = remainingIDs.dropFirst(Self.pageSize)
        }
        return Page(stories: stories, remainingIDs: remainingIDs)
    }
}
