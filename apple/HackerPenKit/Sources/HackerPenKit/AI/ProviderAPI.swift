import Foundation

/// What differs between the providers: addresses, headers and JSON.
protocol ProviderAPI: Sendable {
    /// Asks for one page of the models that the key can use.
    func modelListRequest(after cursor: String?, key: String) -> URLRequest
    func modelPage(from data: Data) throws -> ModelPage

    func answerRequest(for prompt: AIPrompt, model: String, key: String) throws -> URLRequest
    /// Throws an `AIFailure` when the model stopped before it finished.
    func answer(from data: Data) throws -> String
    /// Whether a failure is about the key.
    func rejectsKey(status: Int, data: Data) -> Bool
}

extension ProviderAPI {
    func rejectsKey(status: Int, data: Data) -> Bool { status == 401 }
}

struct ModelPage: Hashable, Sendable {
    let ids: [String]
    var nextCursor: String?
}

extension AIProvider {
    var api: any ProviderAPI {
        switch self {
        case .openAI: OpenAIAPI()
        case .anthropic: AnthropicAPI()
        case .gemini: GeminiAPI()
        }
    }
}

extension URLRequest {
    init(_ url: URL, headers: [String: String]) {
        self.init(url: url)
        allHTTPHeaderFields = headers
    }

    init(_ url: URL, headers: [String: String], json body: some Encodable) throws {
        self.init(url, headers: headers)
        httpMethod = "POST"
        httpBody = try JSONEncoder().encode(body)
        setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
}
