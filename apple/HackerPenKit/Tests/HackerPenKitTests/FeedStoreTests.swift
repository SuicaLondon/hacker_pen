import Foundation
import Testing
@testable import HackerPenKit

@MainActor
struct FeedStoreTests {
    private let server = FakeServer()
    private let store: FeedStore

    init() {
        store = FeedStore(feed: .new, client: HackerNewsClient(transport: server))
    }

    private func serve(_ ids: ClosedRange<Int>) async {
        for id in ids { await server.story(id, title: "Story \(id)") }
        await server.feed(.new, Array(ids))
    }

    @Test func `The first page has twenty stories`() async {
        await serve(1...50)
        await store.load()
        #expect(store.phase == .loaded)
        #expect(store.stories.map(\.id) == Array(1...20))
        #expect(store.nextPage == .available)
    }

    @Test func `Reading on loads page after page`() async throws {
        await serve(1...45)
        await store.load()
        store.loadNextPage()
        #expect(store.nextPage == .loading)
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.map(\.id) == Array(1...40))

        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.map(\.id) == Array(1...45))
        #expect(store.nextPage == .none)
        #expect(await server.count("item/21.json") == 1)
    }

    @Test func `A page without stories is skipped`() async throws {
        await serve(1...45)
        for id in 21...40 { await server.story(id, type: "job") }
        await store.load()
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.map(\.id) == Array(1...20) + Array(41...45))
    }

    @Test func `A failed page can be tried again`() async throws {
        await serve(1...25)
        await server.answer("item/21.json", "", status: 500)
        await store.load()
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.nextPage == .failed(.status(500)))
        #expect(store.stories.count == 20)

        await server.story(21)
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.count == 25)
    }

    @Test func `A failed load can be tried again`() async {
        await store.load()
        #expect(store.phase == .failed(.offline))
        await serve(1...2)
        await store.load()
        #expect(store.phase == .loaded)
        #expect(store.stories.count == 2)
    }

    @Test func `An empty feed is loaded`() async {
        await server.feed(.new, [])
        await store.load()
        #expect(store.phase == .loaded)
        #expect(store.stories.isEmpty)
        #expect(store.nextPage == .none)
    }

    @Test func `Loading twice asks once`() async {
        await serve(1...2)
        async let first: Void = store.load()
        async let second: Void = store.load()
        _ = await (first, second)
        await store.load()
        #expect(await server.count("newstories.json") == 1)
    }

    @Test func `A refresh brings new stories and new scores`() async {
        await serve(1...2)
        await store.load()
        await server.story(2, title: "Changed")
        await server.story(3)
        await server.feed(.new, [3, 2])
        await store.refresh()
        #expect(store.stories.map(\.id) == [3, 2])
        #expect(store.stories.last?.title == "Changed")
        #expect(!store.isRefreshing)
    }

    @Test func `A failed refresh keeps the stories`() async {
        await serve(1...2)
        await store.load()
        await server.answer("newstories.json", "", status: 500)
        await store.refresh()
        #expect(store.phase == .loaded)
        #expect(store.stories.map(\.id) == [1, 2])
        #expect(store.refreshFailure == .status(500))

        await server.feed(.new, [2])
        await store.refresh()
        #expect(store.refreshFailure == nil)
        #expect(store.stories.map(\.id) == [2])
    }

    @Test func `A page that arrives after a refresh is dropped`() async throws {
        await serve(1...40)
        await store.load()
        await server.hold("item/21.json")
        store.loadNextPage()
        try await eventually { await server.count("item/21.json") == 1 }

        await server.feed(.new, [5, 6])
        await store.refresh()
        await server.release("item/21.json")
        try await Task.sleep(for: .milliseconds(20))
        #expect(store.stories.map(\.id) == [5, 6])
        #expect(store.nextPage == .none)
    }

    @Test func `A refresh starts an interrupted page again`() async throws {
        await serve(1...40)
        await store.load()
        await server.hold("item/21.json")
        store.loadNextPage()
        try await eventually { await server.count("item/21.json") == 1 }

        await server.story(41)
        await server.feed(.new, [41] + Array(1...40))
        await store.refresh()
        #expect(store.stories.map(\.id) == [41] + Array(1...19))
        #expect(store.nextPage == .loading)
        await server.release("item/21.json")
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.map(\.id) == [41] + Array(1...39))
    }
}
