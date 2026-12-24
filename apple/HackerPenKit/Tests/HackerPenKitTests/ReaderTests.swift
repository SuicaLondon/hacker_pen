import Foundation
import Testing
@testable import HackerPenKit

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ReaderTests {
    private let server = FakeServer()
    private let services: Services
    private let reader: Reader

    init() async throws {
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
        try await eventually { article.commentsPhase != .loading }
        return article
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
        reader.isNewsVisible = false
        reader.show(.summary)
        reader.goBack()
        #expect(!reader.isPanelOpen)
        #expect(reader.article != nil)

        reader.goBack()
        #expect(reader.article == nil)
        #expect(reader.panel == .comments)
        #expect(reader.isNewsVisible)
        reader.goBack()
    }

    @Test func `The panel needs an article`() {
        reader.show(.comments)
        #expect(!reader.isPanelOpen)
    }

    @Test func `A closed article stops loading`() async throws {
        await server.hold("item/10.json")
        weak let article = try await open(1)
        try await eventually { await server.count("item/10.json") == 1 }
        reader.closeArticle()
        await server.release("item/10.json")
        try await eventually { article == nil }
        try await Task.sleep(for: .milliseconds(20))
        #expect(await server.count("item/11.json") == 0)
    }

    // MARK: Comments

    @Test func `Reloading brings new comments and drops translations`() async throws {
        let article = try await openWithComments(1)
        let first = try #require(article.comments.first)
        await first.toggleTranslation()
        #expect(first.visibleTranslation == "done")

        await server.story(1, title: "New title", kids: [20])
        await article.reloadComments()
        #expect(article.comments.map(\.id) == [20])
        #expect(article.story.title == "New title")
    }

    @Test func `Comments stay on screen while they reload`() async throws {
        let article = try await openWithComments(1)
        await server.hold("item/20.json")
        async let reload: Void = article.reloadComments()
        try await eventually { await server.count("item/20.json") == 2 }
        #expect(article.commentsPhase == .loading)
        #expect(article.comments.count == 4)
        await server.release("item/20.json")
        await reload
        #expect(article.commentsPhase == .loaded)
    }

    @Test func `A failed discussion can be loaded again`() async throws {
        await server.answer("item/20.json", "", status: 500)
        let article = try await openWithComments(1)
        #expect(article.commentsPhase == .failed(.status(500)))
        await server.comment(20)
        await article.reloadComments()
        #expect(article.commentsPhase == .loaded)
        #expect(article.comments.count == 4)
    }

    // MARK: Summary

    @Test func `Asking for the summary starts it once`() async throws {
        let summary = try #require(try await open(1).summary)
        reader.show(.summary)
        try await eventually { summary.state == .ready("done") }
        reader.show(.comments)
        reader.show(.summary)
        #expect(await server.count(chat) == 1)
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
        let kids = Array(101...120)
        await server.story(3, kids: [100])
        await server.comment(100, kids: kids)
        for id in kids { await server.comment(id, text: "Reply \(id)") }
        let article = try await openWithComments(3)

        let picky = PickyModel(server: server, rejects: "Reply 105")
        let services = Services(transport: picky, secrets: TemporarySecretStore(["openai": "secret"]), defaults: .temporary())
        services.settings.activate("gpt-6-luna", from: .openAI)
        let other = Article(story: article.story, client: services.hackerNews, assistant: services.assistant, settings: services.settings)
        try await eventually { other.commentsPhase == .loaded }
        await other.translateReplies(to: other.comments[0])
        #expect(other.comments.count { $0.visibleTranslation != nil } == 19)
        #expect(other.comments.first { $0.id == 105 }?.translation.state == .failed(.provider(message: "No.")))
        #expect(await picky.mostAtOnce <= 6)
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
        await server.release(chat)
        await translation
        #expect(comment.translation.state == .notRequested)
    }

    @Test func `New settings end the translation of a thread`() async throws {
        let article = try await openWithComments(1)
        await server.hold(chat)
        async let translation: Void = article.translateReplies(to: article.comments[0])
        try await eventually { await server.count(chat) == 2 }
        #expect(article.comments[0].isTranslatingReplies)
        services.settings.display = .paragraphPairs
        #expect(!article.comments[0].isTranslatingReplies)
        await server.release(chat)
        await translation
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
