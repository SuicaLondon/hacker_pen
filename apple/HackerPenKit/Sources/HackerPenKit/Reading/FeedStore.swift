public import Foundation
public import Observation

/// The stories of one feed, loaded page by page.
@MainActor
@Observable
public final class FeedStore {
    public enum Phase: Hashable, Sendable {
        case idle
        /// The first stories appear group by group.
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

    private struct Page {
        var stories: [Story] = []
        /// Can be more than the number of stories, because jobs and deleted stories are left out.
        var idCount = 0
    }

    private static let pageSize = 2 * FrontPageSection.period
    /// How long a story waits for its picture and for words. Most of them are there after half of this time.
    private static let preparationTime = Duration.milliseconds(800)
    /// In seconds. Younger stories stay as they are when the reader comes back.
    private static let freshAge: TimeInterval = 5 * 60
    /// In seconds. Older stories are not worth showing while the new ones load, because hardly any of them would stay.
    private static let usefulAge: TimeInterval = 60 * 60

    public let feed: Feed
    public private(set) var phase = Phase.idle
    public private(set) var stories: [Story] = []
    /// They are complete when their story appears, and do not change after that, so that nothing moves.
    private var storyPreviews: [Story.ID: StoryPreview] = [:]
    public private(set) var nextPage = NextPage.none
    /// When Hacker News had the stories in this order.
    public private(set) var date: Date?
    public private(set) var isRefreshing = false
    /// Set when a refresh failed that the reader asked for. The earlier stories stay. The reader can dismiss it.
    public var refreshFailure: RequestFailure?
    /// Whether the reader has not scrolled away from the first story. Only then can new stories arrive without being asked for.
    public var isAtTop = true

    private let client: HackerNewsClient
    private let archive: StoryArchive
    private let previews: Previews
    @ObservationIgnored private var remainingIDs: ArraySlice<Int> = []
    @ObservationIgnored private var nextPageTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// Whether the reader waits for the refresh that is running.
    @ObservationIgnored private var isRefreshAsked = false

    init(feed: Feed, client: HackerNewsClient, archive: StoryArchive, previews: Previews) {
        self.feed = feed
        self.client = client
        self.archive = archive
        self.previews = previews
    }

    /// What to show of a story besides its title.
    public func preview(of story: Story) -> StoryPreview {
        if story.isPlaceholder { return .placeholder }
        // The reader has just forbidden what is on screen.
        if !previews.readsLinkedPages { return previews.preview(of: story) }
        return storyPreviews[story.id] ?? StoryPreview()
    }

    // MARK: The first page

    /// Makes sure that there are stories, and that they are not too old. Called whenever the reader comes to the feed.
    public func update() {
        if phase == .idle, let page = archive.page(of: feed) { show(page) }
        guard phase == .loaded, let date else {
            if phase != .loading { load() }
            return
        }
        // A clock that was set back makes stories from the future.
        let age = abs(date.timeIntervalSinceNow)
        guard age > Self.freshAge, isAtTop, !isRefreshing else { return }
        if age > Self.usefulAge {
            load()
        } else {
            startRefresh(isAsked: false)
        }
    }

    /// Stops a refresh that the reader has not asked for. Returns whether there was one.
    func stopUpdate() -> Bool {
        guard isRefreshing, !isRefreshAsked else { return false }
        refreshTask?.cancel()
        isRefreshing = false
        return true
    }

    /// Starts again from the first page with new data. The stories on screen stay until it arrives.
    public func refresh() async {
        guard phase == .loaded else { return update() }
        await startRefresh(isAsked: true).value
    }

    /// Starts with an empty list. Earlier stories only come back when there are no others.
    private func load() {
        let earlier = currentPage
        nextPageTask?.cancel()
        refreshFailure = nil
        clear()
        nextPage = .none
        phase = .loading
        Task {
            do {
                remainingIDs = try await client.storyIDs(in: feed, refresh: false)[...]
                date = .now
                try await loadPage(from: remainingIDs, after: 0, refresh: false) { append($0) }
                finishPage()
                save()
            } catch {
                let failure = RequestFailure(error)
                if !stories.isEmpty {
                    nextPage = .failed(failure)
                } else if let earlier {
                    show(earlier)
                    refreshFailure = failure
                } else {
                    phase = .failed(failure)
                    return
                }
            }
            phase = .loaded
        }
    }

    /// - Parameter isAsked: Whether the reader has asked for it. Otherwise, nothing may move or appear in front of them.
    @discardableResult
    private func startRefresh(isAsked: Bool) -> Task<Void, Never> {
        refreshTask?.cancel()
        isRefreshing = true
        isRefreshAsked = isAsked
        if isAsked { refreshFailure = nil }
        let task = Task { await replaceStories(isAsked: isAsked) }
        refreshTask = task
        return task
    }

    private func replaceStories(isAsked: Bool) async {
        let result: Result<StoryArchive.Page, any Error>
        do {
            let ids = try await client.storyIDs(in: feed, refresh: isAsked)[...]
            var page = Page()
            try await loadPage(from: ids, after: 0, refresh: isAsked) { part in
                page.stories += part.stories
                page.idCount += part.idCount
            }
            result = .success(.init(stories: page.stories, remainingIDs: Array(ids.dropFirst(page.idCount)), date: .now))
        } catch {
            result = .failure(error)
        }
        // The reader has asked again in the meantime, or opened a story.
        guard !Task.isCancelled else { return }
        isRefreshing = false

        switch result {
        case .success(let page):
            guard isAsked || isAtTop else { return }
            let wasLoadingNextPage = nextPage == .loading
            show(page)
            save()
            // The reader still waits at the end of the list, but now for the stories after these.
            if wasLoadingNextPage { loadNextPage() }
        case .failure(let error):
            if isAsked { refreshFailure = RequestFailure(error) }
        }
    }

    private var currentPage: StoryArchive.Page? {
        guard let date, !stories.isEmpty else { return nil }
        return .init(stories: stories, remainingIDs: Array(remainingIDs), date: date)
    }

    private func show(_ page: StoryArchive.Page) {
        nextPageTask?.cancel()
        clear()
        append(Page(stories: page.stories))
        remainingIDs = page.remainingIDs[...]
        date = page.date
        refreshFailure = nil
        finishPage()
        phase = .loaded
    }

    private func save() {
        guard let page = currentPage else { return }
        Task { [archive, feed] in await archive.save(page, of: feed) }
    }

    // MARK: The pages after it

    /// Continues after the last story. Does nothing while a page is loading.
    public func loadNextPage() {
        switch nextPage {
        case .none, .loading: return
        case .available, .failed: nextPage = .loading
        }
        nextPageTask = Task {
            do {
                try await loadPage(from: remainingIDs, after: stories.count, refresh: false) { append($0) }
                finishPage()
            } catch {
                guard !Task.isCancelled else { return }
                nextPage = .failed(RequestFailure(error))
            }
        }
    }

    private func append(_ page: Page) {
        // After a failure, a part of a group is on screen. A photograph in the rest would take the place of one of its stories.
        let isRestOfGroup = !stories.count.isMultiple(of: FrontPageSection.period)
        for story in page.stories {
            var preview = previews.preview(of: story)
            if isRestOfGroup, preview.look == .photo { preview.look = .graphic }
            storyPreviews[story.id] = preview
        }
        stories += page.stories
        remainingIDs = remainingIDs.dropFirst(page.idCount)
    }

    private func clear() {
        stories = []
        storyPreviews = [:]
    }

    private func finishPage() {
        nextPage = remainingIDs.isEmpty ? .none : .available
    }

    /// Loads one page and hands over its stories in groups whose places do not change any more.
    ///
    /// - Parameter count: How many stories are there already. After a failure, only the rest of a page is missing.
    private func loadPage(
        from ids: ArraySlice<Int>, after count: Int, refresh: Bool, receive: (Page) -> Void
    ) async throws {
        var count = count
        var group = Page()
        let limit = Self.preparationTime
        let stories = client.stories(ids, count: Self.pageSize - count % Self.pageSize, refresh: refresh) { [previews] story in
            await previews.prepare(story, for: limit)
        }
        do {
            for try await story in stories {
                try Task.checkCancellation()
                group.idCount += 1
                guard let story else { continue }
                group.stories.append(story)
                count += 1
                if count.isMultiple(of: FrontPageSection.period) {
                    receive(group)
                    group = Page()
                }
            }
            try Task.checkCancellation()
        } catch {
            // What arrived before the failure can still be read.
            if !Task.isCancelled { receive(group) }
            throw error
        }
        receive(group)
    }
}
