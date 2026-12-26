import Foundation
import Testing
@testable import HackerPenKit

@MainActor
struct FeedStoreTests {
    private let server = FakeServer()
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var archive: StoryArchive { StoryArchive(folder: folder) }
    private let store: FeedStore

    init() {
        store = Self.store(server, StoryArchive(folder: folder))
    }

    private static func store(_ server: FakeServer, _ archive: StoryArchive, previewFolder: URL? = nil) -> FeedStore {
        let client = HackerNewsClient(transport: server)
        let previews = Previews(client: client, transport: server, defaults: .temporary(), folder: previewFolder)
        return FeedStore(feed: .new, client: client, archive: archive, previews: previews)
    }

    private func serve(_ ids: ClosedRange<Int>) async {
        for id in ids { await server.story(id, title: "Story \(id)") }
        await server.feed(.new, Array(ids))
    }

    private func load() async throws {
        store.update()
        try await eventually { store.phase != .loading }
    }

    /// Saves the first stories of an earlier launch.
    private func archive(_ ids: ClosedRange<Int>, age: Duration) async throws {
        await serve(ids)
        let client = HackerNewsClient(transport: server)
        var stories: [Story] = []
        for try await story in client.stories(ids, count: ids.count, refresh: false) { stories.append(try #require(story)) }
        await archive.save(.init(stories: stories, remainingIDs: [90], date: .now - TimeInterval(age.components.seconds)), of: .new)
    }

    // MARK: Pages

    @Test func `The first page has twenty stories`() async throws {
        await serve(1...50)
        try await load()
        #expect(store.phase == .loaded)
        #expect(store.stories.map(\.id) == Array(1...20))
        #expect(store.nextPage == .available)
    }

    @Test func `Stories appear in groups of ten, as soon as those before them are there`() async throws {
        await serve(1...20)
        await server.hold("item/13.json")
        store.update()
        try await eventually { !store.stories.isEmpty }
        try await eventually { await server.count("item/20.json") == 1 }
        try await Task.sleep(for: .milliseconds(20))
        #expect(store.stories.map(\.id) == Array(1...10))
        #expect(store.phase == .loading)

        await server.release("item/13.json")
        try await eventually { store.phase == .loaded }
        #expect(store.stories.map(\.id) == Array(1...20))
    }

    @Test func `A story appears with what there is to see of it`() async throws {
        await serve(1...2)
        await server.answer("/article", #"<meta name="description" content="Words">"#)
        await server.hold("/article")
        store.update()
        try await eventually { await server.count("/article") > 0 }
        #expect(store.stories.isEmpty)
        await server.release("/article")
        try await eventually { store.phase == .loaded }
        #expect(store.preview(of: store.stories[0]).teaser == "Words")
    }

    @Test func `A slow website does not hold back a story for long`() async throws {
        await serve(1...2)
        await server.answer("/article", #"<meta name="description" content="Words">"#)
        await server.hold("/article")
        #expect(try await ContinuousClock().measure { try await load() } < .seconds(10))
        #expect(store.stories.count == 2)
        let story = store.stories[0]
        #expect(store.preview(of: story) == StoryPreview())

        // The words arrive too late for this list, because they would move what the reader is looking at.
        await server.release("/article")
        try await Task.sleep(for: .milliseconds(20))
        #expect(store.preview(of: story) == StoryPreview())
        await store.refresh()
        #expect(store.preview(of: story).teaser == "Words")
    }

    @Test func `Reading on loads page after page`() async throws {
        await serve(1...45)
        try await load()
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

    @Test func `Every page has twenty stories, whatever is left out`() async throws {
        await serve(1...65)
        for id in [4, 7] + Array(23...44) { await server.story(id, type: "job") }
        try await load()
        #expect(store.stories.map(\.id) == [1, 2, 3, 5, 6] + Array(8...22))
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.count == 40)
        #expect(store.stories.last?.id == 64)
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.last?.id == 65)
        #expect(store.nextPage == .none)
    }

    @Test(arguments: [3, 23])
    func `A page continues after the story that failed`(id: Int) async throws {
        await serve(1...25)
        await server.answer("item/\(id).json", "", status: 500)
        try await load()
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.phase == .loaded)
        #expect(store.nextPage == .failed(.status(500)))
        #expect(store.stories.map(\.id) == Array(1..<id))

        await server.story(id)
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.map(\.id) == Array(1...25))
        #expect(await server.count("item/1.json") == 1)
    }

    /// The reader looks at this group when they ask for the rest of it.
    @Test func `The rest of a group does not move its stories`() async throws {
        await serve(1...20)
        await server.answer("item/14.json", "", status: 500)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let page = #"{"date":0,"page":{"address":"https://example.com/article","content":{},"look":"photo"}}"#
        try Data("{\((14...20).map { "\"\($0)\":\(page)" }.joined(separator: ","))}".utf8).write(to: folder.appending(path: "Previews.json"))
        let store = Self.store(server, archive, previewFolder: folder)
        func order() -> [Int] {
            FrontPageSection.sections(of: store.stories, columns: 2) { store.preview(of: $0).look }.flatMap(\.stories).map(\.id)
        }
        store.update()
        try await eventually { store.phase == .loaded }
        let before = order()
        #expect(before.count == 13)

        await server.story(14)
        store.loadNextPage()
        try await eventually { store.nextPage != .loading }
        #expect(store.stories.count == 20)
        #expect(order().starts(with: before))
    }

    @Test func `A failed load can be tried again`() async throws {
        try await load()
        #expect(store.phase == .failed(.offline))
        await serve(1...2)
        try await load()
        #expect(store.phase == .loaded)
        #expect(store.stories.count == 2)
    }

    @Test func `An empty feed is loaded`() async throws {
        await server.feed(.new, [])
        try await load()
        #expect(store.phase == .loaded)
        #expect(store.stories.isEmpty)
        #expect(store.nextPage == .none)
    }

    @Test func `Stories of the last minutes stay as they are`() async throws {
        try await archive(1...3, age: .seconds(2 * 60))
        store.update()
        #expect(store.stories.count == 3)
        #expect(!store.isRefreshing)
        #expect(await server.count("newstories.json") == 0)
    }

    // MARK: Refresh

    @Test func `A refresh brings new stories and new scores`() async throws {
        await serve(1...2)
        try await load()
        await server.story(2, title: "Changed")
        await server.story(3)
        await server.feed(.new, [3, 2])
        await store.refresh()
        #expect(store.stories.map(\.id) == [3, 2])
        #expect(store.stories.last?.title == "Changed")
        #expect(!store.isRefreshing)
    }

    @Test func `A failed refresh keeps the stories`() async throws {
        await serve(1...2)
        try await load()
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
        try await load()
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
        try await load()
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

    // MARK: The next launch

    @Test func `The next launch starts with the first page of the last one`() async throws {
        await serve(1...45)
        await server.answer("item/1.json", """
            {"id":1,"type":"story","by":"pg","time":1,"title":"Ask HN","score":5,"descendants":7,"kids":[8],
             "text":"See <a href=\\"https://example.com\\">this</a>.<p><pre><code>let <i>a</i> = 1</code></pre>"}
            """)
        try await load()
        store.loadNextPage()
        try await eventually { store.stories.count == 40 && archive.page(of: .new) != nil }

        let next = Self.store(FakeServer(), archive)
        next.update()
        #expect(next.phase == .loaded)
        #expect(next.stories == Array(store.stories.prefix(20)))
        #expect(next.nextPage == .available)
        #expect(next.date == store.date)
        #expect(!next.isRefreshing)
    }

    @Test func `Stories of the last hour stay until the new ones are there`() async throws {
        try await archive(1...3, age: .seconds(20 * 60))
        await serve(4...5)
        store.update()
        #expect(store.stories.map(\.id) == [1, 2, 3])
        try await eventually { store.stories.map(\.id) == [4, 5] }
        #expect(!store.isRefreshing)
        #expect(store.date.map { $0.timeIntervalSinceNow > -60 } == true)
    }

    @Test func `Nothing moves while the reader is in the middle of the page`() async throws {
        try await archive(1...3, age: .seconds(20 * 60))
        await serve(4...5)
        await server.hold("item/5.json")
        store.update()
        try await eventually { await server.count("item/5.json") == 1 }
        store.isAtTop = false
        await server.release("item/5.json")
        try await eventually { !store.isRefreshing }
        #expect(store.stories.map(\.id) == [1, 2, 3])

        store.update()
        #expect(!store.isRefreshing)
        store.isAtTop = true
        store.update()
        try await eventually { store.stories.map(\.id) == [4, 5] }
    }

    @Test func `Only a refresh that the reader has not asked for can be stopped`() async throws {
        try await archive(1...3, age: .seconds(20 * 60))
        await serve(4...5)
        await server.hold("item/5.json")
        store.update()
        try await eventually { await server.count("item/5.json") == 1 }
        #expect(store.stopUpdate())
        #expect(!store.isRefreshing)
        #expect(!store.stopUpdate())
        await server.release("item/5.json")
        try await Task.sleep(for: .milliseconds(20))
        #expect(store.stories.map(\.id) == [1, 2, 3])

        await server.hold("item/4.json")
        async let refresh: Void = store.refresh()
        try await eventually { store.isRefreshing }
        #expect(!store.stopUpdate())
        await server.release("item/4.json")
        await refresh
        #expect(store.stories.map(\.id) == [4, 5])
    }

    @Test func `Only a refresh that the reader asked for reports a failure`() async throws {
        try await archive(1...3, age: .seconds(20 * 60))
        await server.answer("newstories.json", "", status: 500)
        store.update()
        try await eventually { await server.count("newstories.json") == 1 && !store.isRefreshing }
        #expect(store.refreshFailure == nil)
        await store.refresh()
        #expect(store.refreshFailure == .status(500))
        #expect(store.stories.count == 3)

        // Newer stories make the message wrong, whoever has asked for them.
        await serve(4...5)
        store.update()
        try await eventually { store.stories.map(\.id) == [4, 5] }
        #expect(store.refreshFailure == nil)
    }

    @Test(arguments: [.seconds(2 * 60 * 60), .seconds(-2 * 60 * 60)] as [Duration])
    func `Old stories only appear when there are no others`(age: Duration) async throws {
        try await archive(1...3, age: age)
        await server.answer("newstories.json", "", status: 500)
        store.update()
        #expect(store.phase == .loading)
        #expect(store.stories.isEmpty)
        try await eventually { store.phase == .loaded }
        #expect(store.stories.map(\.id) == [1, 2, 3])
        #expect(store.refreshFailure == .status(500))

        await serve(4...5)
        try await load()
        #expect(store.stories.map(\.id) == [4, 5])
        #expect(store.refreshFailure == nil)
    }

    @Test func `A file that cannot be read is the same as none`() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"stories":[{"id":1}]}"#.utf8).write(to: folder.appending(path: "new.json"))
        await serve(4...5)
        try await load()
        #expect(store.stories.map(\.id) == [4, 5])
    }
}
