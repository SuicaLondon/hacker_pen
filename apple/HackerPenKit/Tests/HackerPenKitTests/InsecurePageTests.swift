import Foundation
import Testing
@testable import HackerPenKit

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct InsecurePageTests {
    @Test func `Returns the page as text, without running its scripts`() async throws {
        let html = """
            <p>Gr\u{FC}\u{DF}e</p><script>document.body.textContent = "changed"</script>
            """
        let server = try await LocalServer(["/story": .init(
            headers: ["Content-Type": "text/html; charset=iso-8859-1"], body: try #require(html.data(using: .isoLatin1))
        )])
        let url = try server.url("/story")
        let (data, response) = try await InsecurePage.load(URLRequest(url: url))
        #expect(String(decoding: data, as: UTF8.self).contains("<p>Grüße</p>"))
        #expect(response.url == url)
        #expect(response.statusCode == 200)
        #expect(response.mimeType == "text/html")
        #expect(response.textEncodingName == "utf-8")
    }

    @Test func `Returns plain text as HTML, and keeps its status`() async throws {
        let server = try await LocalServer(["/story": .init(
            status: "410 Gone", headers: ["Content-Type": "text/plain"], body: Data("Use <b> here.".utf8)
        )])
        let (data, response) = try await InsecurePage.load(URLRequest(url: server.url("/story")))
        #expect(WebPageText.extract(from: String(decoding: data, as: UTF8.self), limit: 100) == "Use <b> here.")
        #expect(response.statusCode == 410)
        #expect(response.mimeType == "text/html")
    }

    @Test func `Asks for nothing but the page, because the rest may never arrive`() async throws {
        let html = "<p>Hello</p><img src=other><link rel=stylesheet href=other><iframe src=other></iframe>"
        let server = try await LocalServer([
            "/story": .init(headers: ["Content-Type": "text/html"], body: Data(html.utf8)),
            "/other": .init(isUnfinished: true),
        ])
        let (data, _) = try await InsecurePage.load(URLRequest(url: server.url("/story")))
        #expect(String(decoding: data, as: UTF8.self).contains("<p>Hello</p>"))
        #expect(server.requests.count == 1)
    }

    @Test func `Follows a page that has moved`() async throws {
        let moved = "<meta http-equiv=refresh content='0;url=/new'>"
        let server = try await LocalServer([
            "/story": .init(headers: ["Content-Type": "text/html"], body: Data(moved.utf8)),
            "/new": .init(headers: ["Content-Type": "text/html"], body: Data("<p>Hello</p>".utf8)),
        ])
        let (data, _) = try await InsecurePage.load(URLRequest(url: server.url("/story")))
        #expect(String(decoding: data, as: UTF8.self).contains("<p>Hello</p>"))
    }

    @Test func `A page that is lost halfway is a failure`() async throws {
        let type = ["Content-Type": "text/html; charset=utf-8"]
        let server = try await LocalServer(["/story": .init(headers: type, body: Data("<p>Hello</p>".utf8), isUnfinished: true)])
        let page = Task { try await InsecurePage.load(URLRequest(url: server.url("/story"))) }
        try await eventually { !server.requests.isEmpty }
        try await Task.sleep(for: .milliseconds(300))

        server.disconnect()
        let error = await #expect(throws: URLError.self) { try await page.value }
        #expect(error?.code == .networkConnectionLost)
    }

    @Test func `Does not wait for a file without text`() async throws {
        let server = try await LocalServer(["/story": .init(
            headers: ["Content-Type": "application/pdf"], body: Data("%PDF".utf8)
        )])
        let (data, response) = try await InsecurePage.load(URLRequest(url: server.url("/story")))
        #expect(data.isEmpty)
        #expect(response.mimeType == "application/pdf")
    }

    @Test func `Tells why there is no page`() async throws {
        let url = try await LocalServer([:]).url("/story")
        let error = await #expect(throws: URLError.self) { try await InsecurePage.load(URLRequest(url: url)) }
        #expect(error?.code == .cannotConnectToHost)
    }
}
