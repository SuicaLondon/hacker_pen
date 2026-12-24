import Foundation
import Testing
@testable import HackerPenKit

@MainActor
struct ReaderTests {
    private let server = FakeServer()
    private let services: Services
    private let reader: Reader

    init() async {
        services = Services(transport: server, secrets: TemporarySecretStore(["openai": "secret"]), defaults: .temporary())
        services.settings.activate("gpt-6-luna", from: .openAI)
        reader = Reader(services: services)

        await server.story(1, kids: [10, 20])
        await server.comment(10, text: "First", kids: [11])
        await server.comment(11, text: "Reply", kids: [12])
        await server.comment(12, text: "Nested")
        await server.comment(20, text: "Second")
        await server.story(2, title: "Ask HN", url: nil)
        await server.answer("/article", "<p>Page</p>")
        await answerAI("done")
    }

    private func answerAI(_ text: String, status: Int = 200) async {
        await server.answer(chat, #"{"choices":[{"message":{"content":"\#(text)"}}]}"#, status: status)
    }

    private let chat = "/v1/chat/completions"

    private func open(_ id: Int) async throws -> Article {
        reader.open(try #require(await services.hackerNews.story(id)))
        return try #require(reader.article)
    }

    private func openWithComments(_ id: Int) async throws -> Article {
        let article = try await open(id)
        try await eventually { article.commentsPhase != .loading && !article.isRefreshing }
        return article
    }

    /// Story 3 with a comment that has twenty replies, more than are translated at the same time.
    private func serveLongThread() async {
        let replies = Array(101...120)
        await server.story(3, kids: [100])
        await server.comment(100, kids: replies)
        for id in replies { await server.comment(id, text: "Reply \(id)") }
    }

    // MARK: Window

    @Test func `Opening a story loads its discussion`() async throws {
        let article = try await openWithComments(1)
        #expect(article.commentsPhase == .loaded)
        #expect(article.comments.map(\.id) == [10, 11, 12, 20])
        #expect(article.comments.map(\.replyCount) == [1, 1, 0, 0])
        #expect(!reader.isPanelOpen)
    }

    @Test func `The panel stays open for the next story`() async throws {
        _ = try await open(1)
        reader.show(.summary)
        let article = try await open(2)
        #expect(reader.isPanelOpen)
        #expect(reader.panel == .summary)
        #expect(article.id == 2)
    }

    @Test func `Opening the same story again changes nothing`() async throws {
        let article = try await openWithComments(1)
        #expect(try await open(1) === article)
    }

    @Test func `Going back closes the panel and then the article`() async throws {
        _ = try await open(1)
        reader.toggleNews()
        #expect(!reader.showsNews)
        reader.show(.summary)
        reader.goBack()
        #expect(!reader.isPanelOpen)
        #expect(reader.article != nil)

        reader.goBack()
        #expect(reader.article == nil)
        #expect(reader.panel == .comments)
        reader.goBack()

        _ = try await open(1)
        #expect(reader.showsNews)
    }

    @Test func `The panel takes the place of the stories where only two columns fit`() async throws {
        _ = try await open(1)
        reader.room = .twoColumns
        reader.show(.comments)
        #expect(!reader.showsNews)

        reader.room = .threeColumns
        #expect(reader.showsNews)

        reader.room = .twoColumns
        reader.goBack()
        #expect(reader.showsNews)
    }

    @Test func `Bringing the stories back closes the panel where only two columns fit`() async throws {
        _ = try await open(1)
        reader.room = .twoColumns
        reader.show(.comments)
        reader.toggleNews()
        #expect(reader.showsNews)
        #expect(!reader.isPanelOpen)
    }

    @Test func `Stories that the reader hid stay hidden`() async throws {
        _ = try await open(1)
        reader.toggleNews()
        reader.show(.comments)
        reader.goBack()
        #expect(!reader.showsNews)
        _ = try await open(2)
        #expect(!reader.showsNews)
    }

    @Test func `The stories cannot be hidden without an article`() {
        reader.toggleNews()
        #expect(reader.showsNews)
    }

    @Test func `Where one column fits, the stories replace the article`() async throws {
        _ = try await open(1)
        reader.room = .oneColumn
        #expect(!reader.showsNews)
        reader.toggleNews()
        #expect(reader.article == nil)
        #expect(reader.showsNews)
    }

    @Test func `Hidden stories come back after a time with one column`() async throws {
        _ = try await open(1)
        reader.toggleNews()
        reader.room = .oneColumn
        reader.room = .threeColumns
        #expect(reader.showsNews)
    }

    @Test func `Going back closes a profile first`() async throws {
        _ = try await open(1)
        reader.show(.comments)
        reader.profileID = "ada"
        reader.goBack()
        #expect(reader.profileID == nil)
        #expect(reader.isPanelOpen)

        reader.profileID = "ada"
        reader.isPanelOpen = false
        #expect(reader.profileID == nil)
    }

    @Test func `Selecting a story in the list opens it`() async throws {
        await server.feed(.top, [1, 2])
        await reader.store(for: .top).load()
        reader.selectedStoryID = 2
        #expect(reader.article?.id == 2)

        reader.selectedStoryID = nil
        reader.selectedStoryID = 99
        #expect(reader.article?.id == 2)
    }

    @Test func `Only the feed on screen shows the article`() async throws {
        let article = try await open(1)
        #expect(reader[articleIn: .top] === article)
        #expect(reader[articleIn: .new] == nil)

        reader[articleIn: .new] = nil
        #expect(reader.article === article)
        reader[articleIn: .top] = nil
        #expect(reader.article == nil)
    }

    @Test func `The feed stays while the list of stories changes its size`() {
        reader.isNewsResizing = true
        reader.feed = .ask
        #expect(reader.feed == .top)
        reader.isNewsResizing = false
        reader.feed = .ask
        #expect(reader.feed == .ask)
    }

    @Test func `The panel needs an article`() {
        reader.show(.comments)
        #expect(!reader.isPanelOpen)
    }

    @Test func `A story that was closed by mistake comes back as it was`() async throws {
        let article = try await openWithComments(1)
        article.topCommentID = 20
        await article.comments[0].toggleTranslation()
        await article.generateSummary()
        reader.show(.summary)
        reader.closeArticle()
        #expect(reader.article == nil)

        #expect(try await openWithComments(1) === article)
        #expect(!reader.isPanelOpen)
        #expect(article.topCommentID == 20)
        #expect(article.comments[0].visibleTranslation == "done")
        #expect(article.summary?.state == .ready("done"))
        #expect(await server.count("item/10.json") == 1)
    }

    @Test func `A story that was closed comes back with newer comments`() async throws {
        let article = try await openWithComments(1)
        reader.closeArticle()
        await server.story(1, kids: [10, 20, 30])
        await server.comment(30)
        _ = try await services.hackerNews.story(1, refresh: true)

        _ = try await openWithComments(1)
        #expect(article.comments.map(\.id) == [10, 11, 12, 20, 30])
    }

    @Test func `Another story ends the one that was closed before`() async throws {
        await server.hold("item/10.json")
        weak let article = try await open(1)
        try await eventually { await server.count("item/10.json") == 1 }
        reader.closeArticle()
        #expect(article != nil)

        _ = try await open(2)
        await server.release("item/10.json")
        try await eventually { article == nil }
        try await Task.sleep(for: .milliseconds(20))
        #expect(await server.count("item/11.json") == 0)
    }

    // MARK: Comments

    @Test func `Reloading brings new comments and keeps the translations of the others`() async throws {
        let article = try await openWithComments(1)
        await article.comments[0].toggleTranslation()
        await article.comments[3].toggleTranslation()
        #expect(article.comments.map(\.visibleTranslation) == ["done", nil, nil, "done"])

        await server.story(1, title: "New title", kids: [20, 10])
        await server.comment(10, text: "Edited")
        await server.comment(20, text: "Second", kids: [21])
        await server.comment(21)
        await article.refreshComments()
        #expect(article.story.title == "New title")
        #expect(article.comments.map(\.id) == [20, 21, 10])
        #expect(article.comments.map(\.replyCount) == [1, 0, 0])
        #expect(article.comments.map(\.visibleTranslation) == ["done", nil, nil])
    }

    @Test func `Comments stay on screen while they reload`() async throws {
        let article = try await openWithComments(1)
        await server.hold("item/20.json")
        async let reload: Void = article.refreshComments()
        try await eventually { await server.count("item/20.json") == 2 }
        #expect(article.isRefreshing)
        #expect(article.comments.count == 4)
        await server.release("item/20.json")
        await reload
        #expect(!article.isRefreshing)
    }

    @Test func `A failed refresh keeps the comments`() async throws {
        let article = try await openWithComments(1)
        await server.answer("item/20.json", "", status: 500)
        await article.refreshComments()
        #expect(article.commentsPhase == .loaded)
        #expect(article.comments.count == 4)
        #expect(article.refreshFailure == .status(500))
        #expect(!article.isRefreshing)

        await server.comment(20)
        await article.refreshComments()
        #expect(article.refreshFailure == nil)
    }

    @Test func `A failed discussion continues where it stopped`() async throws {
        await server.hold("item/20.json")
        await server.answer("item/20.json", "", status: 500)
        let article = try await open(1)
        try await eventually { article.comments.count == 3 }
        await server.release("item/20.json")
        try await eventually { article.commentsPhase == .failed(.status(500)) }

        await server.comment(20)
        await article.retryComments()
        #expect(article.commentsPhase == .loaded)
        #expect(article.comments.count == 4)
        #expect(await server.count("item/10.json") == 1)
        #expect(await server.count("item/20.json") == 2)
    }

    // MARK: Summary

    @Test func `Asking for the summary starts it once`() async throws {
        let summary = try #require(try await open(1).summary)
        reader.show(.summary)
        try await eventually { summary.state == .ready("done") }
        reader.show(.comments)
        reader.show(.summary)
        await Task.yield()
        #expect(summary.state == .ready("done"))
        #expect(await server.count(chat) == 1)
    }

    @Test func `A new summary is read from its start`() async throws {
        let article = try await open(1)
        article.topSummaryBlockID = 4
        await article.generateSummary()
        #expect(article.summary?.state == .ready("done"))
        #expect(article.topSummaryBlockID == nil)
    }

    @Test func `Another story does not start a summary by itself`() async throws {
        await server.story(3)
        _ = try await open(1)
        reader.show(.summary)
        let summary = try #require(try await openWithComments(3).summary)
        #expect(reader.panel == .summary)
        #expect(summary.state == .notRequested)
    }

    @Test func `A post without a page has no summary`() async throws {
        #expect(try await open(2).summary == nil)
        reader.show(.summary)
        #expect(reader.panel == .summary)
    }

    @Test func `A failed summary can be tried again`() async throws {
        await answerAI("", status: 500)
        let summary = try #require(try await open(1).summary)
        await summary.generate()
        #expect(summary.state == .failed(.connection(.status(500))))
        await answerAI("done")
        await summary.generate()
        #expect(summary.state == .ready("done"))
    }

    // MARK: Translation

    @Test func `A translation is requested once and then only shown or hidden`() async throws {
        let comment = try #require(try await openWithComments(1).comments.first)
        #expect(comment.visibleTranslation == nil)
        await comment.toggleTranslation()
        #expect(comment.visibleTranslation == "done")
        await comment.toggleTranslation()
        #expect(comment.visibleTranslation == nil)
        await comment.toggleTranslation()
        #expect(comment.visibleTranslation == "done")
        #expect(await server.count(chat) == 1)
    }

    @Test func `Translating replies covers the whole thread below`() async throws {
        let article = try await openWithComments(1)
        await article.translateReplies(to: article.comments[0])
        #expect(article.comments.map { $0.visibleTranslation != nil } == [false, true, true, false])
        #expect(!article.comments[0].isTranslatingReplies)
    }

    @Test func `One failure does not stop the other replies`() async throws {
        await serveLongThread()
        let article = try await openWithComments(3)

        let picky = PickyModel(server: server, rejects: "Reply 105")
        let services = Services(transport: picky, secrets: TemporarySecretStore(["openai": "secret"]), defaults: .temporary())
        services.settings.activate("gpt-6-luna", from: .openAI)
        let other = Article(story: article.story, client: services.hackerNews, assistant: services.assistant, settings: services.settings)
        try await eventually { other.commentsPhase == .loaded }
        #expect(await other.translateReplies(to: other.comments[0]) == .provider(message: "No."))
        #expect(other.comments.count { $0.visibleTranslation != nil } == 19)
        #expect(other.comments.first { $0.id == 105 }?.translation.state == .failed(.provider(message: "No.")))
        #expect(await picky.mostAtOnce <= 6)
    }

    @Test func `Closing the article ends the translation of a thread`() async throws {
        await serveLongThread()
        let article = try await openWithComments(3)

        await server.hold(chat)
        async let translation = article.translateReplies(to: article.comments[0])
        try await eventually { await server.count(chat) == 6 }
        reader.closeArticle()
        await server.release(chat)
        _ = await translation
        #expect(await server.count(chat) == 6)

        _ = try await openWithComments(3)
        await article.translateReplies(to: article.comments[0])
        #expect(await server.count(chat) == 20)
    }

    @Test func `New settings withdraw answers without asking again`() async throws {
        let article = try await openWithComments(1)
        let summary = try #require(article.summary)
        await summary.generate()
        await article.comments[0].toggleTranslation()

        services.settings.language = .korean
        #expect(summary.state == .notRequested)
        #expect(article.comments[0].visibleTranslation == nil)
        #expect(article.comments.count == 4)
        #expect(await server.count(chat) == 2)
    }

    @Test func `An answer for old settings arrives in vain`() async throws {
        let comment = try #require(try await openWithComments(1).comments.first)
        await server.hold(chat)
        async let translation: Void = comment.toggleTranslation()
        try await eventually { await server.count(chat) == 1 }
        #expect(comment.translation.state == .loading)

        services.settings.language = .korean
        #expect(comment.translation.state == .notRequested)
        try await services.settings.saveKey("secret", for: .anthropic)
        services.settings.activate("claude-haiku-5-5", from: .anthropic)
        await server.answer("/v1/messages", #"{"content":[{"type":"text","text":"new"}]}"#)
        await comment.toggleTranslation()

        await server.release(chat)
        await translation
        #expect(comment.visibleTranslation == "new")
    }

    @Test func `New settings end the translation of a thread`() async throws {
        await serveLongThread()
        let article = try await openWithComments(3)
        await server.hold(chat)
        async let translation = article.translateReplies(to: article.comments[0])
        try await eventually { await server.count(chat) == 6 }
        #expect(article.comments[0].isTranslatingReplies)
        services.settings.display = .paragraphPairs
        #expect(!article.comments[0].isTranslatingReplies)
        await server.release(chat)
        _ = await translation
        #expect(await server.count(chat) == 6)
        #expect(article.comments.allSatisfy { $0.translation.state == .notRequested })
    }

    @Test func `A missing key leads to the settings`() async throws {
        try await services.settings.removeKey(for: .openAI)
        let comment = try #require(try await openWithComments(1).comments.first)
        await comment.toggleTranslation()
        #expect(comment.translation.state == .failed(.missingKey))
        #expect(AIFailure.missingKey.needsSettings)
        #expect(await server.count(chat) == 0)
    }
}

/// Passes requests on, but declines one text and counts how many answers are written at the same time.
private actor PickyModel: HTTPTransport {
    private let server: FakeServer
    private let rejects: String
    private var running = 0
    private(set) var mostAtOnce = 0

    init(server: FakeServer, rejects: String) {
        self.server = server
        self.rejects = rejects
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let body = request.httpBody else { return try await server.send(request) }
        running += 1
        mostAtOnce = max(mostAtOnce, running)
        try await Task.sleep(for: .milliseconds(2))
        running -= 1
        guard String(decoding: body, as: UTF8.self).contains(rejects) else { return try await server.send(request) }
        let response = HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!
        return (Data(#"{"error":{"message":"No."}}"#.utf8), response)
    }
}
