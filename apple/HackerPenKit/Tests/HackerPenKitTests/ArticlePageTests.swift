import Foundation
import Testing
import WebKit
@testable import HackerPenKit

@MainActor
struct LinkPolicyTests {
    private let policy = LinkPolicy(story: URL(string: "https://example.com/story")!)

    @Test(arguments: ["https://example.com", "HTTP://example.com", "about:blank", "data:text/html,Hi"])
    func `Web addresses open in the same page`(address: String) {
        #expect(policy.destination(of: URL(string: address), isTapped: true) == .samePage)
        #expect(policy.destination(of: URL(string: address), isTapped: false) == .samePage)
    }

    @Test(arguments: ["mailto:someone@example.com", "tel:123", "itms-apps://example.com"])
    func `Other addresses leave the app only when the reader taps them`(address: String) {
        #expect(policy.destination(of: URL(string: address), isTapped: true) == .elsewhere)
        #expect(policy.destination(of: URL(string: address), isTapped: false) == .nowhere)
    }

    @Test func `An unusual address of the story itself is tried`() throws {
        let address = try #require(URL(string: "gopher://example.com/story"))
        #expect(LinkPolicy(story: address).destination(of: address, isTapped: false) == .samePage)
    }

    @Test func `A missing address leads nowhere`() {
        #expect(policy.destination(of: nil, isTapped: true) == .nowhere)
    }
}

/// Loads pages from memory through a scheme that only these tests know.
@MainActor
struct ArticlePageTests {
    private let server = PageServer()

    @Test func `Shows the page of the story`() async throws {
        server.pages["/story"] = "<title>Story</title><p>Hello"
        let page = try page("/story")

        try await eventually { page.hasContent }
        #expect(page.webPage.title == "Story")
        #expect(page.failure == nil)
    }

    @Test func `Explains why a page did not load, and loads it again`() async throws {
        let page = try page("/story")

        try await eventually { page.failure != nil }
        #expect(page.failure == .notLoaded(PageServer.outage.localizedDescription))

        server.pages["/story"] = "<title>Story</title><p>Hello"
        page.retry()
        #expect(page.failure == nil)

        try await eventually { page.hasContent }
        #expect(page.webPage.title == "Story")
        #expect(page.failure == nil)
    }

    @Test func `Retries the link that failed, not the story`() async throws {
        server.pages["/story"] = "<title>Story</title><p>Hello"
        let page = try page("/story")
        try await eventually { page.hasContent }

        page.webPage.load(try url("/link"))
        try await eventually { page.failure != nil }

        server.pages["/link"] = "<title>Link</title><p>Hello"
        page.retry()
        try await eventually { page.webPage.title == "Link" }
        #expect(page.failure == nil)
    }

    @Test func `Leads back from a link that failed`() async throws {
        server.pages["/story"] = "<title>Story</title><p>Hello"
        let page = try page("/story")
        try await eventually { page.hasContent }
        try await paint(page)

        page.webPage.load(try url("/link"))
        try await eventually { page.failure != nil }
        #expect(page.failure == .linkNotLoaded(PageServer.outage.localizedDescription))

        page.returnToPage()
        #expect(page.failure == nil)
        #expect(page.webPage.title == "Story")
    }

    @Test func `Does not lead back to an empty page`() async throws {
        server.pages["/story"] = "<script>location.replace('link')</script>"
        let page = try page("/story")
        try await eventually { page.failure != nil }
        #expect(page.failure == .notLoaded(PageServer.outage.localizedDescription))
    }

    @Test(arguments: [true, false])
    func `A page that is lost halfway stays only if there is something to see`(isPainted: Bool) async throws {
        let site = try await LocalServer(["/story": .init(headers: Self.html, body: Data("<title>Story</title>".utf8), isUnfinished: true)])
        let page = ArticlePage(url: try site.url("/story"))
        try await eventually { page.webPage.title == "Story" }
        #expect(!page.hasContent)
        if isPainted { try await paint(page) }

        site.disconnect()
        try await eventually { !page.webPage.isLoading }
        try await Task.sleep(for: .milliseconds(100))
        #expect((page.failure == nil) == isPainted)
    }

    @Test func `A link that is lost before there is anything to see does not leave an empty page`() async throws {
        let site = try await LocalServer([
            "/story": .init(headers: Self.html, body: Data("<title>Story</title><p>Hello".utf8)),
            "/link": .init(headers: Self.html, body: Data("<!doctype html>".utf8), isUnfinished: true),
        ])
        let page = ArticlePage(url: try site.url("/story"))
        try await eventually { page.hasContent }
        try await paint(page)

        page.webPage.load(try site.url("/link"))
        try await eventually { site.requests.count == 2 }
        try await Task.sleep(for: .milliseconds(100))
        site.disconnect()
        try await eventually { page.failure != nil }
        if case .linkNotLoaded = page.failure { Issue.record("There is no page behind the failure.") }
    }

    @Test func `A file opens elsewhere, and the page with the link stays`() async throws {
        let site = try await LocalServer([
            "/story": .init(headers: ["Content-Type": "text/html"], body: Data("<title>Story</title><a href=file>File</a>".utf8)),
            "/file": .init(headers: ["Content-Type": "application/zip"], body: Data([0x50, 0x4B])),
        ])
        let page = ArticlePage(url: try site.url("/story"))
        var opened: [URL] = []
        page.openElsewhere = { opened.append($0) }
        try await eventually { page.hasContent }

        _ = try await page.webPage.callJavaScript("document.querySelector('a').click()")
        try await eventually { !opened.isEmpty && !page.webPage.isLoading }
        try await Task.sleep(for: .milliseconds(100))
        #expect(opened == [try site.url("/file")])
        #expect(page.failure == nil)
        #expect(page.webPage.title == "Story")
    }

    @Test func `A story that is a file says so`() async throws {
        let site = try await LocalServer(["/story": .init(headers: ["Content-Type": "application/zip"], body: Data([0x50, 0x4B]))])
        let page = ArticlePage(url: try site.url("/story"))
        var opened: [URL] = []
        page.openElsewhere = { opened.append($0) }

        try await eventually { page.failure != nil }
        #expect(page.failure == .notWebPage)
        #expect(opened == [try site.url("/story")])
    }

    @Test func `Opens links for a new window in the same page`() async throws {
        server.pages["/story"] = "<title>Story</title><a target=_blank href='test://pages/link'>Link</a>"
        server.pages["/link"] = "<title>Link</title>"
        let page = try page("/story")
        try await eventually { page.hasContent }

        _ = try await page.webPage.callJavaScript("document.querySelector('a').click()")
        try await eventually { page.webPage.title == "Link" }
    }

    @Test func `Opens a window that the reader asks for in the same page`() async throws {
        server.pages["/story"] = "<title>Story</title><button onclick='window.open(\"link\")'>Open</button>"
        server.pages["/link"] = "<title>Link</title>"
        let page = try page("/story")
        try await eventually { page.hasContent }

        // WebKit treats this like a tap.
        _ = try await page.webPage.callJavaScript("document.querySelector('button').click()")
        try await eventually { page.webPage.title == "Link" }
    }

    @Test func `Ignores a window that the page opens by itself`() async throws {
        server.pages["/story"] = "<title>Story</title><script>window.open('link')</script>"
        server.pages["/link"] = "<title>Link</title>"
        let page = try page("/story")

        try await eventually { page.webPage.title == "Story" && !page.webPage.isLoading }
        try await Task.sleep(for: .milliseconds(100))
        #expect(page.webPage.title == "Story")
    }

    /// A frame of another site, such as an advertisement, tries to take the place of the story.
    @Test(arguments: [
        "window.open('/link')",
        "document.querySelector('a').click()",
        "document.querySelector('a').cloneNode().click()",
        "document.querySelector('form').submit()",
        "document.querySelector('form').requestSubmit()",
    ])
    func `A frame cannot replace the page by itself`(script: String) async throws {
        let html = "<a target=_blank href='/link'>Link</a><form target=_blank action='/link'></form><script>\(script)</script>"
        let other = try await LocalServer(["/frame": .init(headers: ["Content-Type": "text/html"], body: Data(html.utf8))])
        let frame = try other.url("/frame", host: "localhost")
        let story = "<title>Story</title><iframe src='\(frame)'></iframe>"
        let site = try await LocalServer(["/story": .init(headers: ["Content-Type": "text/html"], body: Data(story.utf8))])
        let page = ArticlePage(url: try site.url("/story"))

        try await eventually { !other.requests.isEmpty && page.hasContent && !page.webPage.isLoading }
        try await Task.sleep(for: .milliseconds(100))
        #expect(page.webPage.title == "Story")
        #expect(!other.requests.contains { $0.contains("/link") })
    }

    @Test func `Follows a script to another page in the same window`() async throws {
        server.pages["/story"] = "<a target=_top href='link'>Link</a><script>document.querySelector('a').click()</script>"
        server.pages["/link"] = "<title>Link</title>"
        let page = try page("/story")
        try await eventually { page.webPage.title == "Link" }
    }

    @Test func `An empty window does not replace the page`() async throws {
        server.pages["/story"] = "<title>Story</title><button onclick='window.open(\"about:blank\")'>Open</button>"
        let page = try page("/story")
        try await eventually { page.hasContent }

        _ = try await page.webPage.callJavaScript("document.querySelector('button').click()")
        try await Task.sleep(for: .milliseconds(100))
        #expect(page.webPage.title == "Story")
    }

    @Test func `A closed page that still loads does not stay in memory`() async throws {
        let site = try await LocalServer([
            "/story": .init(headers: ["Content-Type": "text/html"], body: Data("<link rel=stylesheet href=style><p>Hello".utf8)),
            "/style": .init(headers: ["Content-Type": "text/css"], isUnfinished: true),
        ])
        var page: ArticlePage? = ArticlePage(url: try site.url("/story"))
        weak let webPage = page?.webPage
        try await eventually { site.requests.count == 2 }

        page = nil
        try await eventually { webPage == nil }
    }

    @Test func `A page that WebKit stopped loads again when somebody sees it, but not forever`() async throws {
        server.pages["/story"] = "<title>Story</title><p>Hello"
        let page = try page("/story")
        try await eventually { page.hasContent }
        #expect(server.requests == 1)

        await page.handle(WebPage.NavigationError.webContentProcessTerminated)
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.requests == 1)
        page.show(in: UUID())
        try await eventually { server.requests == 2 }

        await page.handle(WebPage.NavigationError.webContentProcessTerminated)
        try await eventually { server.requests == 3 }
        #expect(page.failure == nil)
        await page.handle(WebPage.NavigationError.webContentProcessTerminated)
        #expect(page.failure == .stopped)
    }

    @Test func `A failure stays when WebKit stops the page behind it`() async throws {
        server.pages["/story"] = "<title>Story</title><p>Hello"
        let page = try page("/story")
        page.show(in: UUID())
        try await eventually { page.hasContent }
        try await paint(page)
        page.webPage.load(try url("/link"))
        try await eventually { page.failure != nil }

        await page.handle(WebPage.NavigationError.webContentProcessTerminated)
        #expect(page.failure == .notLoaded(PageServer.outage.localizedDescription))
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.requests == 2)
    }

    @Test func `Only one view shows the page, and the next one waits for it`() throws {
        let page = try page("/story")
        let (old, new) = (UUID(), UUID())

        page.show(in: old)
        page.show(in: new)
        #expect(page.currentView == old)

        page.remove(from: old)
        #expect(page.currentView == new)

        page.remove(from: new)
        #expect(page.currentView == nil)
    }

    @Test func `A view that disappears while it waits does not get the page`() throws {
        let page = try page("/story")
        let (old, passing, new) = (UUID(), UUID(), UUID())

        page.show(in: old)
        page.show(in: passing)
        page.show(in: new)
        page.remove(from: passing)
        page.remove(from: old)
        #expect(page.currentView == new)
    }

    @Test(arguments: [("", 3000), ("place.width = 1; place.height *= 2;", 1500)], [false, true])
    func `The reader comes back to the same place in the page`(
        change: (script: String, position: Int), isInAHurry: Bool
    ) async throws {
        server.pages["/story"] = "<title>Story</title><p style='height: 9000px'>Hello"
        let page = try page("/story")
        let (old, new) = (UUID(), UUID())
        page.show(in: old)
        try await eventually { page.hasContent }
        try await run("scrollTo(0, 3000)", in: page)
        page.pause()
        try await eventually { (try? await run("return window.place !== undefined", in: page)) as? Bool == true }

        // Without a view, the page has another size, and WebKit can lose the place.
        if isInAHurry { page.show(in: new) } else { page.remove(from: old) }
        try await run("scrollTo(0, 100); \(change.script)", in: page)
        if isInAHurry { page.remove(from: old) } else { page.show(in: new) }
        #expect(page.isReturning)
        try await eventually { !page.isReturning }
        #expect(try await run("return Math.round(scrollY)", in: page) as? Int == change.position)
    }

    /// With the encoding, because WebKit would otherwise wait for more before it reads anything.
    private static let html = ["Content-Type": "text/html; charset=utf-8"]

    /// WebKit paints nothing without a window, so the page has to believe it.
    private func paint(_ page: ArticlePage) async throws {
        try await run("performance.getEntriesByName = () => [1]", in: page)
    }

    @discardableResult private func run(_ script: String, in page: ArticlePage) async throws -> Any? {
        try await page.webPage.callJavaScript(script, contentWorld: .defaultClient)
    }

    private func page(_ path: String) throws -> ArticlePage {
        var configuration = WebPage.Configuration()
        configuration.urlSchemeHandlers[try #require(URLScheme("test"))] = server
        return ArticlePage(url: try url(path), configuration: configuration)
    }

    private func url(_ path: String) throws -> URL {
        try #require(URL(string: "test://pages\(path)"))
    }
}

/// Answers with an error for a page that it does not have.
private final class PageServer: URLSchemeHandler, @unchecked Sendable {
    static let outage = URLError(.cannotConnectToHost)

    var pages: [String: String] = [:]
    private(set) var requests = 0

    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, any Error> {
        requests += 1
        return AsyncThrowingStream { continuation in
            guard let url = request.url, let page = pages[url.path()] else {
                return continuation.finish(throwing: URLError(Self.outage.code, userInfo: [NSURLErrorFailingURLErrorKey: request.url as Any]))
            }
            let data = Data(page.utf8)
            continuation.yield(.response(URLResponse(
                url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8"
            )))
            continuation.yield(.data(data))
            continuation.finish()
        }
    }
}
