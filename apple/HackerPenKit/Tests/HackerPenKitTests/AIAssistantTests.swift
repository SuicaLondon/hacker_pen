import Foundation
import Testing
@testable import HackerPenKit

struct AIAssistantTests {
    private let server = FakeServer()
    private let page = URL(string: "https://example.com/article")!
    private var setup = AISetup(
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
            Summarize the following web page in Japanese. Return 3-6 bullet points and one short takeaway.

            URL: https://example.com/article

            Launch Important article text.
            """,
        ])
    }

    @Test func `A page without encryption is asked for with it`() async throws {
        await server.answer("/article", "<p>Text</p>")
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: URL(string: "http://example.com/article")!, using: setup)
        #expect(await server.requests.first?.url == page)
    }

    @Test func `The page's own encoding is used`() async throws {
        let japanese = String.Encoding.shiftJIS
        await server.answer("/article", data: "<p>日本語</p>".data(using: japanese)!, headers: ["Content-Type": "text/html; charset=Shift_JIS"])
        await serveAnswer("ok")
        _ = try await AIAssistant(transport: server).summary(of: page, using: setup)
        #expect(try await sentMessages().last?.hasSuffix("日本語") == true)
    }

    @Test(arguments: [
        (404, "text/html", "<p>Gone</p>", .pageUnavailable),
        (200, "text/html", "<script>only()</script>", .pageHasNoText),
        (200, "application/pdf", "%PDF-1.7", .pageHasNoText),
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
