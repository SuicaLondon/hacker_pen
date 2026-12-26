import Foundation
import Testing
@testable import HackerPenKit

struct AIAssistantTests {
    private let server = FakeServer()
    private let page = URL(string: "https://example.com/article")!
    private let oldLink = URL(string: "http://example.com/article")!
    private let setup = AISetup(
        provider: .openAI,
        model: "gpt-6-luna",
        key: "secret",
        language: .japanese,
        display: .replaceOriginal
    )

    private func serveAnswer(_ text: String) async {
        await server.answer("/v1/chat/completions", #"{"choices":[{"message":{"content":"\#(text)"}}]}"#)
    }

    private func sentMessages() async throws -> [String] {
        struct Body: Decodable {
            struct Message: Decodable { let content: String }
            let messages: [Message]
        }
        let data = try #require(await server.requests.last?.httpBody)
        return try JSONDecoder().decode(Body.self, from: data).messages.map(\.content)
    }

    @Test func `A summary is made from the text of the page`() async throws {
        await server.answer("/article", "<body><h1>Launch</h1><p>Important article text.</p></body>", headers: ["Content-Type": "text/html"])
        await serveAnswer("- Point")
        #expect(try await AIAssistant(transport: server).summary(of: page, using: setup) == "- Point")
        #expect(try await sentMessages() == [
            "You summarize web pages for a Hacker News reader. Be concise, factual, and preserve important technical details.",
            """
            Summarize the following web page in Japanese. \
            Return a Markdown list of 3-6 bullet points and, after a blank line, one short takeaway.

            URL: https://example.com/article

            Launch Important article text.
            """,
        ])
    }

    @Test func `An old link is asked for with encryption`() async throws {
        await server.answer("/article", "<p>Text</p>")
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: oldLink, using: setup)
        #expect(await server.requests.map(\.url?.scheme) == ["https", "https"])
        #expect(await server.requests.first?.url == page)
    }

    @Test(arguments: [nil, 404])
    func `A page that exists only without encryption is summarized too`(secureStatus: Int?) async throws {
        await server.answer("/article", "<p>Old page</p>")
        await serveAnswer("ok")
        let site = SiteWithoutEncryption(server: server, secureStatus: secureStatus)
        #expect(try await AIAssistant(transport: site).summary(of: oldLink, using: setup) == "ok")
        #expect(await server.requests.first?.url == oldLink)
        #expect(try await sentMessages().last?.hasSuffix("Old page") == true)
    }

    @Test func `A page with encryption is never asked for without it`() async throws {
        let site = SiteWithoutEncryption(server: server, secureStatus: nil)
        await #expect(throws: URLError(.secureConnectionFailed)) {
            try await AIAssistant(transport: site).summary(of: page, using: setup)
        }
        #expect(await server.requests.isEmpty)
    }

    @Test(arguments: [
        (type: "text/html; charset=Shift_JIS", html: "<p>日本語</p>"),
        (type: "text/html", html: "<meta charset=shift_jis><p>日本語</p>"),
        (type: "text/html", html: "<META http-equiv='Content-Type' content='text/html; charset=Shift_JIS'><p>日本語</p>"),
    ])
    func `The page's own encoding is used`(type: String, html: String) async throws {
        await server.answer("/article", data: try #require(html.data(using: .shiftJIS)), headers: ["Content-Type": type])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        #expect(try await sentMessages().last?.hasSuffix("日本語") == true)
    }

    @Test(arguments: [
        (name: "shift_jis", encoding: CFStringEncodings.dosJapanese, text: "日本語の①番のページ"),
        (name: "euc-kr", encoding: .dosKorean, text: "한국어 펲 페이지"),
    ])
    func `An unusual character does not cost the rest of the page`(
        name: String, encoding: CFStringEncodings, text: String
    ) async throws {
        let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(encoding.rawValue)))
        let data = try #require(text.data(using: encoding))
        await server.answer("/article", data: data, headers: ["Content-Type": "text/html; charset=\(name)"])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        let sent = try #require(try await sentMessages().last)
        #expect(sent.contains(text.prefix(4)))
        #expect(sent.hasSuffix(text.suffix(3)))
    }

    @Test func `Old pages mean the characters of Windows`() async throws {
        let data = try #require("<p>It’s 5 € – “cheap”</p>".data(using: .windowsCP1252))
        await server.answer("/article", data: data, headers: ["Content-Type": "text/html; charset=iso-8859-1"])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        #expect(try await sentMessages().last?.hasSuffix("It’s 5 € – “cheap”") == true)
    }

    @Test func `A page that names the wrong encoding is still read`() async throws {
        await server.answer("/article", "<p>Grüße</p>", headers: ["Content-Type": "text/html; charset=us-ascii"])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        #expect(try await sentMessages().last?.hasSuffix("Grüße") == true)
    }

    @Test func `Plain text is not taken for HTML`() async throws {
        await server.answer("/article", "Use <script> here.\nIt works.\n", headers: ["Content-Type": "text/plain"])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        #expect(try await sentMessages().last?.hasSuffix("\n\nUse <script> here.\nIt works.") == true)
    }

    @Test(arguments: [
        (404, "text/html", "<p>Gone</p>", .pageUnavailable),
        (200, "text/html", "<script>only()</script>", .pageHasNoText),
        (200, "application/pdf", "%PDF-1.7", .pageHasNoText),
        (200, "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "PK", .pageHasNoText),
    ] as [(Int, String, String, AIFailure)])
    func `A page that cannot be read costs nothing`(status: Int, type: String, body: String, expected: AIFailure) async {
        await server.answer("/article", body, status: status, headers: ["Content-Type": type])
        await #expect(throws: expected) { try await AIAssistant(transport: server).summary(of: page, using: setup) }
        #expect(await server.count("/v1/chat/completions") == 0)
    }

    @Test(arguments: [
        (.replaceOriginal, "Translate this comment into Japanese:\n\nHello"),
        (.paragraphPairs, """
            Translate this comment into Japanese.
            Preserve the same paragraph count and paragraph order. Return only the translated paragraphs, separated by blank lines. \
            Do not include the original text or commentary.

            Hello
            """),
    ] as [(TranslationDisplay, String)])
    func `The request for a translation fits how it is shown`(display: TranslationDisplay, expected: String) async throws {
        await serveAnswer("こんにちは")
        let setup = AISetup(provider: .openAI, model: "gpt-6-luna", key: "secret", language: .japanese, display: display)
        #expect(try await AIAssistant(transport: server).translation(of: "Hello", using: setup) == "こんにちは")
        #expect(try await sentMessages() == [
            "You translate Hacker News comments. Preserve code, URLs, usernames, and quoted text. Do not add commentary.",
            expected,
        ])
    }

    @Test func `The same request is paid for once`() async throws {
        await serveAnswer("ok")
        let assistant = AIAssistant(transport: server)
        _ = try await assistant.translation(of: "Hello", using: setup)
        _ = try await assistant.translation(of: "Hello", using: setup)
        #expect(await server.requests.count == 1)

        let french = AISetup(provider: .openAI, model: "gpt-6-luna", key: "secret", language: .french, display: .replaceOriginal)
        _ = try await assistant.translation(of: "Hello", using: french)
        #expect(await server.requests.count == 2)
    }
}

/// Passes requests on, except those for the encrypted version of `example.com`.
private struct SiteWithoutEncryption: HTTPTransport {
    let server: FakeServer
    /// What the encrypted version answers. `nil` when there is none.
    let secureStatus: Int?

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url, url.scheme == "https", url.host() == "example.com" else {
            return try await server.send(request)
        }
        guard let secureStatus else { throw URLError(.secureConnectionFailed) }
        return (Data(), HTTPURLResponse(url: url, statusCode: secureStatus, httpVersion: nil, headerFields: nil)!)
    }
}
