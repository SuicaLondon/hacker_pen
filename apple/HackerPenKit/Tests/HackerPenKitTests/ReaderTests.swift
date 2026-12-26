import Foundation
import Testing
@testable import HackerPenKit

@MainActor
struct ReaderTests {
    private let server = FakeServer()
    private let services: Services
    private let reader: Reader

    init() async {
        services = Self.services(transport: server)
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

    private static func services(transport: any HTTPTransport, storyFolder: URL? = nil) -> Services {
        let services = Services(
            transport: transport,
            secrets: TemporarySecretStore(["openai": "secret"]),
            defaults: .temporary(),
            storyFolder: storyFolder
        )
        services.settings.activate("gpt-6-luna", from: .openAI)
        return services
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
        #expect(article.comments.map(\.endsThread) == [false, false, true, true])
        #expect(!reader.isPanelOpen)
    }

    @Test func `The panel stays open for the next story`() async throws {
        await server.story(3)
        _ = try await open(1)
        reader.show(.summary)
        let article = try await open(3)
        #expect(reader.isPanelOpen)
        #expect(reader.panel == .summary)
        #expect(article.id == 3)
    }

    @Test func `Opening the same story again changes nothing`() async throws {
        let article = try await openWithComments(1)
        #expect(try await open(1) === article)
    }

    @Test func `Going back closes the panel and then the article`() async throws {
        _ = try await open(1)
        reader.show(.summary)
        reader.goBack()
        #expect(!reader.isPanelOpen)
        #expect(reader.article != nil)

        reader.goBack()
        #expect(reader.article == nil)
        #expect(reader.panel == .comments)
        reader.goBack()
        #expect(reader.showsNews)
    }

    @Test func `The button of the open panel closes it`() async throws {
        _ = try await open(1)
        reader[isOpen: .comments] = true
        #expect(reader.isPanelOpen)
        #expect(!reader[isOpen: .summary])

        reader[isOpen: .summary] = true
        #expect(reader.panel == .summary)
        #expect(!reader[isOpen: .comments])

        reader[isOpen: .summary] = false
        #expect(!reader.isPanelOpen)
        #expect(!reader[isOpen: .summary])
    }

    @Test(arguments: [
        ("iPhone 18 Pro, sideways", CGSize(width: 750, height: 402), false),
        ("iPhone Air, sideways", CGSize(width: 776, height: 420), true),
        ("iPhone 18 Pro Max, sideways", CGSize(width: 832, height: 440), true),
        ("iPad Air 11-inch, upright", CGSize(width: 820, height: 1180), false),
        ("iPad Pro 13-inch, upright", CGSize(width: 1032, height: 1376), true),
        ("iPad mini, sideways", CGSize(width: 1133, height: 744), true),
        ("MacBook Air 13-inch, with a sidebar", CGSize(width: 1230, height: 870), true),
    ])
    func `A column fits beside an article in a wide window`(window: String, size: CGSize, fits: Bool) {
        #expect(Reader.fitsColumn(in: size) == fits)
    }

    @Test func `The panel takes the place of the stories, so the article keeps its width`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        #expect(reader.hasColumn)
        #expect(reader.showsNews)

        reader.show(.comments)
        #expect(reader.hasColumn)
        #expect(!reader.showsNews)

        reader.showsNews = true
        #expect(reader.hasColumn)
        #expect(!reader.isPanelOpen)
    }

    @Test func `Hiding the stories gives the article the whole width`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        reader.showsNews = false
        #expect(!reader.hasColumn)

        // The article keeps its width now as well. The panel is below it.
        reader.show(.comments)
        #expect(!reader.hasColumn)
        #expect(reader.isPanelOpen)
        reader.goBack()
        #expect(!reader.showsNews)

        _ = try await open(2)
        #expect(!reader.showsNews)
        reader.showsNews = true
        #expect(reader.hasColumn)
    }

    @Test func `Without the column, its panel is gone too`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        reader.show(.comments)
        reader.hasColumn = false
        #expect(!reader.isPanelOpen)
        #expect(!reader.showsNews)
        reader.hasColumn = true
        #expect(reader.showsNews)
    }

    /// The Mac reports a column as closed when it leaves the screen together with its article.
    @Test func `A column that leaves with its article is back for the next one`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        reader.feed = .new
        reader.hasColumn = false
        _ = try await open(2)
        #expect(reader.hasColumn)
    }

    @Test func `Hidden stories stay hidden for the next article`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        reader.showsNews = false
        reader.closeArticle()
        // The front page is not the column.
        #expect(reader.showsNews)
        _ = try await open(2)
        #expect(!reader.showsNews)
    }

    @Test func `The column comes back when the window is wide enough again`() async throws {
        reader.fitsColumn = true
        _ = try await open(1)
        reader.fitsColumn = false
        #expect(!reader.hasColumn)
        reader.hasColumn = false
        reader.fitsColumn = true
        #expect(reader.hasColumn)
    }

    @Test func `The stories cannot be hidden without an article`() async throws {
        reader.showsNews = false
        reader.fitsColumn = true
        #expect(reader.showsNews)
        _ = try await open(1)
        #expect(reader.showsNews)
    }

    @Test func `Without room for a column, showing the stories closes the article`() async throws {
        _ = try await open(1)
        #expect(!reader.showsNews)
        reader.show(.comments)
        #expect(!reader.hasColumn)
        reader.showsNews = true
        #expect(reader.article == nil)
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

    @Test func `The neighbors of a story are the ones before and after it in the feed`() async throws {
        await server.feed(.top, [2, 1])
        reader.updateNews()
        try await eventually { reader.store(for: .top).phase == .loaded }
        #expect(reader.neighbor(1) == nil)

        _ = try await open(2)
        #expect(reader.neighbor(-1) == nil)
        #expect(reader.neighbor(1)?.id == 1)
        reader.open(try #require(reader.neighbor(1)))
        #expect(reader.neighbor(1) == nil)
        #expect(reader.neighbor(-1)?.id == 2)
    }

    @Test func `After the last loaded story comes the next page`() async throws {
        for id in 1...21 { await server.story(id) }
        await server.feed(.top, Array(1...21))
        reader.updateNews()
        try await eventually { reader.store(for: .top).phase == .loaded }

        _ = try await open(19)
        #expect(reader.store(for: .top).nextPage == .available)
        _ = try await open(20)
        try await eventually { reader.neighbor(1)?.id == 21 }
    }

    @Test func `Another feed starts with its stories`() async throws {
        let article = try await open(1)
        reader.show(.comments)
        reader.feed = .ask
        #expect(reader.article == nil)
        reader.feed = .top
        #expect(reader.article == nil)
        #expect(try await open(1) === article)
    }

    @Test func `Only the feed on screen shows the article`() async throws {
        #expect(reader.lastArticle == nil)
        let article = try await open(1)
        #expect(reader[hasArticleIn: .top])
        #expect(!reader[hasArticleIn: .new])

        reader[hasArticleIn: .new] = false
        #expect(reader.article === article)
        reader[hasArticleIn: .top] = false
        #expect(reader.article == nil)
        #expect(reader.lastArticle === article)
    }

    @Test func `The panel needs an article`() {
        reader.show(.comments)
        #expect(!reader.isPanelOpen)
    }

    @Test func `Stories wait behind an article`() async throws {
        await server.feed(.top, [1])
        _ = try await open(2)
        reader.updateNews()
        #expect(reader.store(for: .top).phase == .idle)
        reader.closeArticle()
        try await eventually { reader.store(for: .top).phase == .loaded }

        // Another feed closes the article, so it does not wait.
        await server.feed(.new, [2])
        _ = try await open(2)
        reader.feed = .new
        try await eventually { reader.store(for: .new).phase == .loaded }
    }

    @Test func `An article stops a refresh that the reader has not asked for`() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let services = Self.services(transport: server, storyFolder: folder)
        let reader = Reader(services: services)
        let story = try #require(await services.hackerNews.story(1))
        await services.archive.save(.init(stories: [story], remainingIDs: [], date: .now - 20 * 60), of: .top)
        await server.feed(.top, [2])
        await server.hold("item/2.json")
        reader.updateNews()
        try await eventually { await server.count("item/2.json") == 1 }

        reader.open(story)
        #expect(!reader.store(for: .top).isRefreshing)
        await server.release("item/2.json")
        reader.closeArticle()
        try await eventually { reader.store(for: .top).stories.map(\.id) == [2] }
    }

    @Test func `A story that was closed by mistake comes back as it was`() async throws {
        let article = try await openWithComments(1)
        article.topCommentID = 20
        await article.setTranslated(true, for: .comment(article.comments[0]))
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
        await article.setTranslated(true, for: .comment(article.comments[0]))
        await article.setTranslated(true, for: .comment(article.comments[3]))
        #expect(article.comments.map(\.visibleTranslation) == ["done", nil, nil, "done"])

        await server.story(1, title: "New title", kids: [20, 10])
        await server.comment(10, text: "Edited")
        await server.comment(20, text: "Second", kids: [21])
        await server.comment(21)
        await article.refreshComments()
        #expect(article.story.title == "New title")
        #expect(article.comments.map(\.id) == [20, 21, 10])
        #expect(article.comments.map(\.replyCount) == [1, 0, 0])
        #expect(article.comments.map(\.endsThread) == [false, true, true])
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

    @Test func `A post without a page shows its comments in place of a summary`() async throws {
        _ = try await open(1)
        reader.show(.summary)
        #expect(try await open(2).summary == nil)
        #expect(reader.panel == .comments)
        #expect(reader[isOpen: .comments])
        #expect(!reader[isOpen: .summary])

        // The reader still wants to see a summary where there is one.
        _ = try await open(1)
        #expect(reader[isOpen: .summary])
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
        let article = try await openWithComments(1)
        let comment = article.comments[0]
        #expect(comment.visibleTranslation == nil)
        await article.setTranslated(true, for: .comment(comment))
        #expect(comment.visibleTranslation == "done")
        #expect(comment.isException)
        await article.setTranslated(false, for: .comment(comment))
        #expect(comment.visibleTranslation == nil)
        #expect(!comment.isException)
        await article.setTranslated(true, for: .comment(comment))
        #expect(comment.visibleTranslation == "done")
        #expect(await server.count(chat) == 1)
    }

    @Test func `Only comments that the reader has seen are translated`() async throws {
        let article = try await openWithComments(1)
        article.translateSeen(article.comments[0])
        await article.setTranslated(true, for: .discussion)
        #expect(article.prefersTranslation)
        #expect(article.comments.allSatisfy { $0.needsTranslation })

        article.translateSeen(article.comments[1])
        try await eventually { article.comments[1].visibleTranslation == "done" }
        article.translateSeen(article.comments[1])
        #expect(article.comments.map { $0.visibleTranslation != nil } == [false, true, false, false])
        #expect(await server.count(chat) == 1)

        await article.setTranslated(false, for: .discussion)
        #expect(!article.prefersTranslation)
        #expect(article.comments.allSatisfy { $0.visibleTranslation == nil && !$0.needsTranslation })
    }

    @Test func `The replies to a comment can be translated without it`() async throws {
        let article = try await openWithComments(1)
        await article.setTranslated(true, for: .replies(article.comments[0]))
        #expect(article.comments.map(\.prefersTranslation) == [false, true, true, false])
        #expect(article.comments.map(\.prefersTranslatedReplies) == [true, true, true, false])
        #expect(!article.comments.contains { $0.isException })
    }

    @Test func `The latest choice counts`() async throws {
        let article = try await openWithComments(1)
        await article.setTranslated(true, for: .discussion)
        await article.setTranslated(false, for: .comment(article.comments[2]))
        #expect(article.comments.map(\.isException) == [false, false, true, false])
        await article.setTranslated(false, for: .replies(article.comments[0]))
        #expect(article.comments.map(\.prefersTranslation) == [true, false, false, true])
        #expect(!article.comments.contains { $0.isException })
        await article.setTranslated(true, for: .discussion)
        #expect(article.comments.allSatisfy { $0.prefersTranslation })
    }

    @Test func `New comments follow the choice for their thread`() async throws {
        let article = try await openWithComments(1)
        await article.setTranslated(true, for: .discussion)
        await article.setTranslated(false, for: .replies(article.comments[0]))
        await server.story(1, kids: [10, 20, 30])
        await server.comment(12, text: "Nested", kids: [13])
        await server.comment(13)
        await server.comment(30)
        await article.refreshComments()
        #expect(article.comments.map(\.id) == [10, 11, 12, 13, 20, 30])
        #expect(article.comments.map(\.prefersTranslation) == [true, false, false, false, true, true])
    }

    @Test func `One failure does not stop the other translations`() async throws {
        await serveLongThread()
        let story = try await openWithComments(3).story

        let picky = PickyModel(server: server, rejects: "Reply 105")
        let services = Self.services(transport: picky)
        let article = Article(
            story: story, client: services.hackerNews, assistant: services.assistant, settings: services.settings
        )
        try await eventually { article.commentsPhase == .loaded }
        await article.setTranslated(true, for: .discussion)
        for comment in article.comments { article.translateSeen(comment) }
        try await eventually { article.comments.count { $0.visibleTranslation != nil } == 20 }
        let failed = try #require(article.comments.first { $0.id == 105 })
        #expect(failed.translation.state == .failed(.provider(message: "No.")))
        #expect(article.prefersTranslation)
        #expect(article.translationFailure == nil)
        #expect(await picky.mostAtOnce <= 6)
    }

    @Test func `Several failures in a row end the translation`() async throws {
        await serveLongThread()
        let article = try await openWithComments(3)
        await article.setTranslated(true, for: .discussion)
        article.translateSeen(article.comments[0])
        try await eventually { article.comments[0].visibleTranslation != nil }

        await answerAI("", status: 500)
        for comment in article.comments { article.translateSeen(comment) }
        try await eventually { article.translationFailure == .connection(.status(500)) }
        #expect(!article.prefersTranslation)
        #expect(article.comments.map(\.prefersTranslation) == [true] + Array(repeating: false, count: 20))
        #expect(article.comments[0].isException)
        try await Task.sleep(for: .milliseconds(20))
        #expect(await server.count(chat) < 12)

        // The next choice counts for the comments that failed too.
        await answerAI("done")
        await article.setTranslated(true, for: .discussion)
        #expect(article.comments.dropFirst().allSatisfy { $0.needsTranslation })
        for comment in article.comments { article.translateSeen(comment) }
        try await eventually { article.comments.allSatisfy { $0.visibleTranslation == "done" } }
    }

    @Test func `A rejected key ends the translation at once`() async throws {
        await answerAI("", status: 401)
        let article = try await openWithComments(1)
        await article.setTranslated(true, for: .discussion)
        article.translateSeen(article.comments[0])
        try await eventually { article.translationFailure == .keyRejected }
        #expect(!article.prefersTranslation)
        #expect(!article.comments.contains { $0.needsTranslation })
    }

    @Test func `Closing the article ends its translation`() async throws {
        await serveLongThread()
        let article = try await openWithComments(3)
        await article.setTranslated(true, for: .discussion)

        await server.hold(chat)
        for comment in article.comments { article.translateSeen(comment) }
        try await eventually { await server.count(chat) == 6 }
        reader.closeArticle()
        await server.release(chat)
        try await eventually { article.comments.count { $0.visibleTranslation != nil } == 6 }
        try await Task.sleep(for: .milliseconds(20))
        #expect(await server.count(chat) == 6)

        _ = try await openWithComments(3)
        for comment in article.comments { article.translateSeen(comment) }
        try await eventually { article.comments.allSatisfy { $0.visibleTranslation != nil } }
        #expect(await server.count(chat) == 21)
    }

    @Test func `New settings withdraw answers without asking again`() async throws {
        let article = try await openWithComments(1)
        let summary = try #require(article.summary)
        await summary.generate()
        await article.setTranslated(true, for: .comment(article.comments[0]))

        services.settings.language = .korean
        #expect(summary.state == .notRequested)
        #expect(article.comments[0].visibleTranslation == nil)
        #expect(article.comments.map(\.needsTranslation) == [true, false, false, false])
        #expect(await server.count(chat) == 2)
    }

    @Test func `An answer for old settings arrives in vain`() async throws {
        let article = try await openWithComments(1)
        let comment = article.comments[0]
        await server.hold(chat)
        async let translation: Void = article.setTranslated(true, for: .comment(comment))
        try await eventually { await server.count(chat) == 1 }
        #expect(comment.translation.state == .loading)

        services.settings.language = .korean
        #expect(comment.translation.state == .notRequested)
        try await services.settings.saveKey("secret", for: .anthropic)
        services.settings.activate("claude-haiku-5-5", from: .anthropic)
        await server.answer("/v1/messages", #"{"content":[{"type":"text","text":"new"}]}"#)
        await article.setTranslated(true, for: .comment(comment))

        await server.release(chat)
        await translation
        #expect(comment.visibleTranslation == "new")
    }

    @Test func `Without a key, a translation only leads to the settings`() async throws {
        try await services.settings.removeKey(for: .openAI)
        let article = try await openWithComments(1)
        for scope in [.discussion, .replies(article.comments[0]), .comment(article.comments[0])] as [Article.TranslationScope] {
            await article.setTranslated(true, for: scope)
            #expect(article.translationFailure == .missingKey)
            article.translationFailure = nil
        }
        #expect(AIFailure.missingKey.needsSettings)
        #expect(!article.prefersTranslation)
        #expect(!article.comments.contains { $0.prefersTranslation })
        #expect(await server.count(chat) == 0)
    }

    @Test func `A translation of one comment says why it failed`() async throws {
        await answerAI("", status: 500)
        let article = try await openWithComments(1)
        await article.setTranslated(true, for: .comment(article.comments[0]))
        #expect(article.translationFailure == .connection(.status(500)))

        await answerAI("done")
        await article.setTranslated(true, for: .comment(article.comments[0]))
        #expect(article.translationFailure == nil)
        #expect(article.comments[0].visibleTranslation == "done")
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
