import Foundation
import Synchronization
import Testing
@testable import HackerPenKit

struct HackerNewsClientTests {
    private let server = FakeServer()
    private var client: HackerNewsClient { HackerNewsClient(transport: server) }

    @Test func `A story has everything the list shows`() async throws {
        await server.answer("item/1.json", """
            {"id":1,"type":"story","by":"pg","time":1160418111,"title":" Y Combinator ","score":57,"descendants":15,
             "kids":[15,234509],"url":"https://www.ycombinator.com/a"}
            """)
        let story = try #require(await client.story(1))
        #expect(story.title == "Y Combinator")
        #expect(story.author == "pg")
        #expect(story.date == Date(timeIntervalSince1970: 1_160_418_111))
        #expect(story.score == 57)
        #expect(story.commentCount == 15)
        #expect(story.commentIDs == [15, 234_509])
        #expect(story.url == URL(string: "https://www.ycombinator.com/a"))
        #expect(story.host == "ycombinator.com")
        #expect(story.text == nil)
    }

    @Test func `Missing fields have quiet replacements`() async throws {
        await server.answer("item/1.json", #"{"id":1,"title":"  "}"#)
        let story = try #require(await client.story(1))
        #expect(story.title == nil)
        #expect(story.author == nil)
        #expect(story.score == 0)
        #expect(story.commentCount == 0)
        #expect(story.commentIDs.isEmpty)
        #expect(story.url == nil)
    }

    @Test(arguments: [
        ("https://example.com/a", "https://example.com/a"),
        ("example.com/a", "https://example.com/a"),
        ("http://example.com", "http://example.com"),
        ("javascript:alert(1)", nil),
        ("ftp://example.com", nil),
        ("", nil),
    ] as [(String, String?)])
    func `Only web addresses can be opened`(address: String, expected: String?) {
        #expect(Story.articleURL(from: address)?.absoluteString == expected)
    }

    @Test(arguments: [
        ("https://example.com/a", "E"),
        ("https://en.wikipedia.org/wiki/A", "W"),
        ("https://www.bbc.co.uk/news", "B"),
        ("https://co.uk", "C"),
        ("https://x.ai", "X"),
        ("http://localhost", nil),
        (nil, nil),
    ] as [(String?, String?)])
    func `A website has the first letter of its name`(address: String?, initial: String?) async throws {
        await server.story(1, url: address)
        #expect(try #require(await client.story(1)).siteInitial == initial)
    }

    @Test(arguments: [
        #"null"#,
        #"{"id":1,"type":"job","title":"Hiring"}"#,
        #"{"id":1,"type":"story","title":"Gone","deleted":true}"#,
        #"{"id":1,"type":"story","title":"Dead","dead":true}"#,
    ])
    func `Items that cannot be read are no stories`(json: String) async throws {
        await server.answer("item/1.json", json)
        #expect(try await client.story(1) == nil)
    }

    @Test func `Stories keep the order of the feed`() async throws {
        for id in 1...5 { await server.story(id) }
        await server.hold("item/5.json")
        let stories = client.stories([5, 3, 1, 4], count: 3, refresh: false)
        try await eventually { await server.count("item/1.json") == 1 }
        await server.release("item/5.json")
        var ids: [Int?] = []
        for try await story in stories { ids.append(story?.id) }
        #expect(ids == [5, 3, 1])
        #expect(await server.count("item/4.json") == 0)
    }

    @Test func `Another story takes the place of what is not shown`() async throws {
        for id in 1...5 { await server.story(id) }
        await server.story(1, type: "job")
        await server.story(3, type: "job")
        var ids: [Int?] = []
        for try await story in client.stories(1...5, count: 2, refresh: false) { ids.append(story?.id) }
        #expect(ids == [nil, 2, nil, 4])

        ids = []
        for try await story in client.stories([1, 5, 3], count: 2, refresh: false) { ids.append(story?.id) }
        #expect(ids == [nil, 5, nil])
    }

    @Test func `A story waits until it is prepared`() async throws {
        await server.story(1)
        await server.story(2, type: "job")
        await server.story(3)
        let prepared = Mutex<[Int]>([])
        for try await story in client.stories(1...3, count: 2, refresh: false, prepare: { story in
            await Task.yield()
            prepared.withLock { $0.append(story.id) }
        }) {
            #expect(story == nil || prepared.withLock { $0.contains(story!.id) })
        }
        #expect(prepared.withLock { $0.sorted() } == [1, 3])
    }

    @Test func `A profile has the member's details`() async throws {
        await server.answer("user/pg.json", #"{"id":"pg","created":1160418092,"karma":155111,"about":"Bug <i>fixer</i>.","submitted":[1,2,3]}"#)
        let profile = try #require(await client.profile("pg"))
        #expect(profile.karma == 155_111)
        #expect(profile.submissionCount == 3)
        #expect(profile.joined == Date(timeIntervalSince1970: 1_160_418_092))
        #expect(profile.about?.plainText == "Bug fixer.")
    }

    @Test func `An unknown member has no profile`() async throws {
        await server.answer("user/nobody.json", "null")
        #expect(try await client.profile("nobody") == nil)
    }

    @Test func `A server error is reported with its status`() async {
        await server.answer("item/1.json", "", status: 503)
        await #expect(throws: RequestFailure.status(503)) { try await client.story(1) }
    }

    @Test func `Being offline is recognized`() async {
        let error = await #expect(throws: (any Error).self) { try await client.story(1) }
        #expect(error.map(RequestFailure.init) == .offline)
    }

    @Test func `A second look within a minute asks only once`() async throws {
        await server.story(1)
        let client = client
        _ = try await client.story(1)
        _ = try await client.story(1)
        #expect(await server.count("item/1.json") == 1)

        _ = try await client.story(1, refresh: true)
        #expect(await server.count("item/1.json") == 2)
    }
}

struct RequestCacheTests {
    private struct Failure: Error {}

    @Test func `Callers share a running request`() async throws {
        let server = FakeServer()
        await server.story(1)
        await server.hold("item/1.json")
        let client = HackerNewsClient(transport: server)

        async let first = client.story(1)
        async let second = client.story(1, refresh: true)
        try await eventually { await server.count("item/1.json") > 0 }
        await server.release("item/1.json")
        let ids = try await [first?.id, second?.id]
        #expect(ids == [1, 1])
        #expect(await server.count("item/1.json") == 1)
    }

    @Test func `A failed refresh keeps the remembered value`() async throws {
        let cache = RequestCache<Int, String>(lifetime: .seconds(60), capacity: 10)
        _ = try await cache.value(for: 1) { "old" }
        await #expect(throws: Failure.self) { try await cache.value(for: 1, refresh: true) { throw Failure() } }
        #expect(try await cache.value(for: 1) { "new" } == "old")
    }

    @Test func `A failure is not remembered`() async throws {
        let cache = RequestCache<Int, String>(lifetime: .seconds(60), capacity: 10)
        await #expect(throws: Failure.self) { try await cache.value(for: 1) { throw Failure() } }
        #expect(try await cache.value(for: 1) { "ok" } == "ok")
    }

    @Test func `A value expires`() async throws {
        let cache = RequestCache<Int, String>(lifetime: .zero, capacity: 10)
        _ = try await cache.value(for: 1) { "old" }
        #expect(try await cache.value(for: 1) { "new" } == "new")
    }

    @Test func `The oldest values make room`() async throws {
        let cache = RequestCache<Int, Int>(lifetime: .seconds(60), capacity: 4)
        for key in 1...5 { _ = try await cache.value(for: key) { key } }
        #expect(try await cache.value(for: 5) { 0 } == 5)
        #expect(try await cache.value(for: 1) { 0 } == 0)
    }
}

struct DiscussionTests {
    private let server = FakeServer()

    private func load(_ story: Story) async throws -> [[ThreadedComment]] {
        let loader = DiscussionLoader(client: HackerNewsClient(transport: server), minimumTimeBetweenBatches: .zero)
        var batches: [[ThreadedComment]] = []
        for try await batch in loader.batches(for: story, refresh: false) { batches.append(batch) }
        return batches
    }

    private func story(_ ids: [Int]) async throws -> Story {
        await server.story(1, kids: ids)
        return try #require(await HackerNewsClient(transport: server).story(1))
    }

    @Test func `Replies follow their comment`() async throws {
        await server.comment(10, kids: [11, 12])
        await server.comment(11, kids: [13])
        await server.comment(12)
        await server.comment(13)
        await server.comment(20)
        let comments = try await load(story([10, 20])).flatMap(\.self)
        #expect(comments.map(\.comment.id) == [10, 11, 13, 12, 20])
        #expect(comments.map(\.depth) == [0, 1, 2, 1, 0])
        #expect(comments.map(\.parentID) == [nil, 10, 11, 10, nil])
    }

    @Test func `Deleted and dead comments take their replies with them`() async throws {
        await server.comment(10, kids: [11], flag: "deleted")
        await server.comment(11)
        await server.comment(20, kids: [21], flag: "dead")
        await server.comment(21)
        await server.comment(30)
        #expect(try await load(story([10, 20, 30])).flatMap(\.self).map(\.comment.id) == [30])
    }

    @Test func `Replies to an empty comment take its place`() async throws {
        await server.comment(10, kids: [11])
        await server.comment(11, text: " <p> ", kids: [12])
        await server.comment(12, kids: [13])
        await server.comment(13)
        let comments = try await load(story([10])).flatMap(\.self)
        #expect(comments.map(\.comment.id) == [10, 12, 13])
        #expect(comments.map(\.depth) == [0, 1, 2])
        #expect(comments.map(\.parentID) == [nil, 10, 12])
    }

    @Test func `A comment that is listed in two places is shown once`() async throws {
        await server.comment(10, kids: [11])
        await server.comment(11, kids: [13])
        await server.comment(12)
        await server.comment(13)
        #expect(try await load(story([10, 11, 12])).flatMap(\.self).map(\.comment.id) == [10, 11, 13, 12])

        await server.comment(11, flag: "deleted")
        #expect(try await load(story([10, 11, 12])).flatMap(\.self).map(\.comment.id) == [10, 12])
    }

    @Test func `Comments appear before the whole discussion has arrived`() async throws {
        await server.comment(10)
        await server.comment(20)
        await server.comment(30)
        await server.hold("item/20.json")
        let loader = DiscussionLoader(client: HackerNewsClient(transport: server), minimumTimeBetweenBatches: .zero)
        var batches = try await loader.batches(for: story([10, 20, 30]), refresh: false).makeAsyncIterator()

        #expect(try await batches.next()?.map(\.comment.id) == [10])
        await server.release("item/20.json")
        var rest: [Int] = []
        while let batch = try await batches.next() { rest += batch.map(\.comment.id) }
        #expect(rest == [20, 30])
    }

    @Test func `A failure ends the discussion`() async throws {
        await server.comment(10)
        await #expect(throws: (any Error).self) { try await load(story([10, 20])) }
    }

    @Test func `Large discussions arrive completely and in order`() async throws {
        let threads = Array(stride(from: 100, to: 10_100, by: 100))
        for thread in threads {
            await server.comment(thread, kids: [thread + 1, thread + 2])
            await server.comment(thread + 1, kids: [thread + 3])
            await server.comment(thread + 2)
            await server.comment(thread + 3)
        }
        let ids = try await load(story(threads)).flatMap(\.self).map(\.comment.id)
        #expect(ids == threads.flatMap { [$0, $0 + 1, $0 + 3, $0 + 2] })
    }
}
