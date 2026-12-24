import Foundation
import Testing
@testable import HackerPenKit

private let prompt = AIPrompt(instructions: "Be brief.", input: "Hello")

@Suite struct AIClientModelTests {
    private let server = FakeServer()
    private var client: AIClient { AIClient(transport: server) }

    @Test func `OpenAI models are sorted and listed once`() async throws {
        await server.answer("/v1/models", #"{"data":[{"id":"z-model"},{"id":"a-model"},{"id":"z-model"}]}"#)
        #expect(try await client.models(from: .openAI, key: "secret") == ["a-model", "z-model"])

        let request = try #require(await server.requests.first)
        #expect(request.url?.absoluteString == "https://api.openai.com/v1/models")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        #expect(request.timeoutInterval == 20)
    }

    @Test func `Anthropic models are read page by page`() async throws {
        let server = PagedServer([
            #"{"data":[{"id":"claude-a"}],"has_more":true,"last_id":"claude-a"}"#,
            #"{"data":[{"id":"claude-b"}],"has_more":false,"last_id":"claude-b"}"#,
        ])
        #expect(try await AIClient(transport: server).models(from: .anthropic, key: "secret") == ["claude-a", "claude-b"])

        let requests = await server.requests
        #expect(requests.map { $0.url?.query() } == ["limit=1000", "limit=1000&after_id=claude-a"])
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "x-api-key") == "secret" })
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "anthropic-version") != nil })
    }

    @Test func `Gemini models must be able to write text`() async throws {
        let server = PagedServer([
            """
            {"models":[{"name":"models/gemini-a","supportedGenerationMethods":["generateContent"]},
                       {"name":"models/embedding","supportedGenerationMethods":["embedContent"]},
                       {"name":"models/unknown"}],"nextPageToken":"next"}
            """,
            #"{"models":[{"name":"models/gemini-b","supportedGenerationMethods":["generateContent"]}],"nextPageToken":""}"#,
        ])
        #expect(try await AIClient(transport: server).models(from: .gemini, key: "secret") == ["gemini-a", "gemini-b"])

        let requests = await server.requests
        #expect(requests.map { $0.url?.query() } == ["pageSize=1000", "pageSize=1000&pageToken=next"])
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "x-goog-api-key") == "secret" })
    }

    @Test func `A cursor that repeats ends the list`() async {
        let page = #"{"data":[{"id":"claude-a"}],"has_more":true,"last_id":"claude-a"}"#
        await #expect(throws: AIFailure.modelListUnavailable) {
            try await AIClient(transport: PagedServer([page, page, page])).models(from: .anthropic, key: "secret")
        }
    }

    @Test(arguments: [
        (401, "{}", .keyRejected),
        (403, "{}", .keyRejected),
        (400, "{}", .keyRejected),
        (401, #"{"error":{"message":"Incorrect API key provided."}}"#, .keyRejected),
        (403, #"{"error":{"message":"Country not supported."}}"#, .provider(message: "Country not supported.")),
        (500, "{}", .modelListUnavailable),
        (200, "not json", .modelListUnavailable),
        (200, #"{"models":[]}"#, .modelListUnavailable),
    ] as [(Int, String, AIFailure)])
    func `A list that cannot be loaded has a reason`(status: Int, body: String, expected: AIFailure) async {
        await server.answer("/v1/models", body, status: status)
        await #expect(throws: expected) { try await client.models(from: .openAI, key: "secret") }
    }

    @Test func `An empty list is not a failure`() async throws {
        await server.answer("/v1/models", #"{"data":[]}"#)
        #expect(try await client.models(from: .openAI, key: "secret") == [])
    }

    @Test func `Being offline is a connection failure`() async {
        await #expect(throws: AIFailure.connection(.offline)) { try await client.models(from: .openAI, key: "secret") }
    }
}

@Suite struct AIClientAnswerTests {
    private static let paths: [AIProvider: String] = [
        .openAI: "/v1/chat/completions",
        .anthropic: "/v1/messages",
        .gemini: "/v1beta/models/test-model:generateContent",
    ]

    private let server = FakeServer()

    private func ask(_ provider: AIProvider, answer: String, status: Int = 200) async throws(AIFailure) -> String {
        await server.answer(Self.paths[provider]!, answer, status: status)
        return try await AIClient(transport: server).answer(to: prompt, from: provider, model: "test-model", key: "secret")
    }

    private func sentBody() async throws -> NSDictionary {
        let data = try #require(await server.requests.last?.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    @Test func `OpenAI receives instructions and input as messages`() async throws {
        let answer = try await ask(.openAI, answer: #"{"choices":[{"message":{"content":" hello "},"finish_reason":"stop"}]}"#)
        #expect(answer == "hello")
        #expect(try await sentBody() == [
            "model": "test-model",
            "messages": [["role": "developer", "content": "Be brief."], ["role": "user", "content": "Hello"]],
            "reasoning_effort": "low",
            "max_completion_tokens": 25_000,
            "store": false,
        ])
    }

    @Test func `Anthropic's thinking stays out of the answer`() async throws {
        let answer = try await ask(.anthropic, answer: """
            {"content":[{"type":"thinking","thinking":"hidden"},{"type":"text","text":"hello"},{"type":"text","text":"world"}],
             "stop_reason":"end_turn"}
            """)
        #expect(answer == "hello\nworld")
        #expect(try await sentBody() == [
            "model": "test-model",
            "max_tokens": 16_000,
            "output_config": ["effort": "low"],
            "system": "Be brief.",
            "messages": [["role": "user", "content": "Hello"]],
        ])
    }

    @Test func `Gemini's thoughts stay out of the answer`() async throws {
        let answer = try await ask(.gemini, answer: """
            {"candidates":[{"content":{"parts":[{"thought":true,"text":"hidden"},{"text":"hello"}]},"finishReason":"STOP"}]}
            """)
        #expect(answer == "hello")
        #expect(try await sentBody() == [
            "systemInstruction": ["parts": [["text": "Be brief."]]],
            "contents": [["role": "user", "parts": [["text": "Hello"]]]],
            "generationConfig": ["maxOutputTokens": 16_000, "thinkingConfig": ["thinkingLevel": "low"]],
            "store": false,
        ])
    }

    @Test(arguments: [
        (.openAI, #"{"choices":[{"message":{"content":"half"},"finish_reason":"length"}]}"#, .answerCutOff),
        (.openAI, #"{"choices":[{"message":{"refusal":"No."},"finish_reason":"stop"}]}"#, .declined),
        (.openAI, #"{"choices":[{"message":{"content":""},"finish_reason":"content_filter"}]}"#, .declined),
        (.openAI, #"{"choices":[]}"#, .noAnswer),
        (.openAI, #"{"choices":[{"message":{"content":"  "}}]}"#, .noAnswer),
        (.openAI, "not json", .noAnswer),
        (.anthropic, #"{"content":[{"type":"text","text":"half"}],"stop_reason":"max_tokens"}"#, .answerCutOff),
        (.anthropic, #"{"content":[],"stop_reason":"refusal"}"#, .declined),
        (.anthropic, #"{"content":[],"stop_reason":"end_turn"}"#, .noAnswer),
        (.gemini, #"{"candidates":[{"content":{"parts":[{"text":"half"}]},"finishReason":"MAX_TOKENS"}]}"#, .answerCutOff),
        (.gemini, #"{"candidates":[{"finishReason":"SAFETY"}]}"#, .declined),
        (.gemini, #"{"promptFeedback":{"blockReason":"OTHER"}}"#, .declined),
        (.gemini, #"{}"#, .noAnswer),
    ] as [(AIProvider, String, AIFailure)])
    func `An unfinished answer is a failure`(provider: AIProvider, json: String, expected: AIFailure) async {
        await #expect(throws: expected) { try await ask(provider, answer: json) }
    }

    @Test(arguments: AIProvider.allCases)
    func `The provider's explanation is passed on`(provider: AIProvider) async {
        await #expect(throws: AIFailure.provider(message: "Quota exceeded.")) {
            try await ask(provider, answer: #"{"error":{"message":"Quota exceeded."}}"#, status: 429)
        }
        await #expect(throws: AIFailure.connection(.status(502))) { try await ask(provider, answer: "Bad gateway", status: 502) }
        await #expect(throws: AIFailure.keyRejected) { try await ask(provider, answer: "{}", status: 401) }
    }

    @Test func `Gemini rejects a key like any other bad request`() async {
        let answer = #"{"error":{"message":"API key not valid.","details":[{"reason":"API_KEY_INVALID"},{"locale":"en"}]}}"#
        await #expect(throws: AIFailure.keyRejected) { try await ask(.gemini, answer: answer, status: 400) }
    }
}

struct ModelCatalogTests {
    @Test func `Recommended models come first to last`() {
        #expect(ModelCatalog.recommended(for: .openAI, from: ["gpt-5.6-luna", "gpt-6-astra", "gpt-6-luna"]) == ["gpt-6-luna", "gpt-5.6-luna"])
        #expect(ModelCatalog.recommended(for: .anthropic, from: ["claude-opus-5-6", "claude-haiku-5-5"]) == ["claude-haiku-5-5"])
    }

    @Test func `The newest dated version stands in for a missing model`() {
        let available = ["claude-haiku-5-5-20261001", "claude-haiku-5-5-20261112", "claude-haiku-5-5-preview"]
        #expect(ModelCatalog.recommended(for: .anthropic, from: available) == ["claude-haiku-5-5-20261112"])
        #expect(ModelCatalog.recommended(for: .openAI, from: ["gpt-6-luna-2026-11-02"]) == ["gpt-6-luna-2026-11-02"])
        #expect(ModelCatalog.recommended(for: .anthropic, from: available + ["claude-haiku-5-5"]) == ["claude-haiku-5-5"])
    }

    @Test(arguments: AIProvider.allCases)
    func `Nothing is offered that the provider does not list`(provider: AIProvider) {
        #expect(ModelCatalog.recommended(for: provider, from: ["other"]).isEmpty)
    }
}

/// Answers every request with the next page.
private actor PagedServer: HTTPTransport {
    private var pages: [String]
    private(set) var requests: [URLRequest] = []

    init(_ pages: [String]) {
        self.pages = pages
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data(pages.removeFirst().utf8), response)
    }
}
