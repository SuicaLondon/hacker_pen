import Foundation

struct GeminiAPI: ProviderAPI {
    private let baseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/")!

    func modelListRequest(after cursor: String?, key: String) -> URLRequest {
        var query = [URLQueryItem(name: "pageSize", value: "1000")]
        if let cursor { query.append(URLQueryItem(name: "pageToken", value: cursor)) }
        return URLRequest(baseURL.appending(path: "models").appending(queryItems: query), headers: headers(key))
    }

    func modelPage(from data: Data) throws -> ModelPage {
        struct Response: Decodable {
            struct Model: Decodable {
                let name: String
                let supportedGenerationMethods: [String]?
            }
            let models: [Model]
            let nextPageToken: String?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        return ModelPage(
            ids: response.models
                .filter { $0.supportedGenerationMethods?.contains("generateContent") == true }
                .map { String($0.name.trimmingPrefix("models/")) },
            nextCursor: response.nextPageToken
        )
    }

    func answerRequest(for prompt: AIPrompt, model: String, key: String) throws -> URLRequest {
        struct Body: Encodable {
            struct Content: Encodable {
                struct Part: Encodable { let text: String }
                var role: String?
                let parts: [Part]
            }
            struct GenerationConfiguration: Encodable {
                struct Thinking: Encodable {
                    // The lowest level that every recommended model accepts.
                    let thinkingLevel = "low"
                }
                // Includes the model's thinking, so it is much higher than an answer needs.
                let maxOutputTokens = 16_000
                let thinkingConfig = Thinking()
            }
            let systemInstruction: Content
            let contents: [Content]
            let generationConfig = GenerationConfiguration()
            let store = false
        }
        return try URLRequest(
            baseURL.appending(path: "models/\(model):generateContent"),
            headers: headers(key),
            json: Body(
                systemInstruction: .init(parts: [.init(text: prompt.instructions)]),
                contents: [.init(role: "user", parts: [.init(text: prompt.input)])]
            )
        )
    }

    func answer(from data: Data) throws -> String {
        struct Response: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable {
                        let text: String?
                        let thought: Bool?
                    }
                    let parts: [Part]?
                }
                let content: Content?
                let finishReason: String?
            }
            struct PromptFeedback: Decodable { let blockReason: String? }
            let candidates: [Candidate]?
            let promptFeedback: PromptFeedback?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let candidate = response.candidates?.first else {
            throw response.promptFeedback?.blockReason == nil ? AIFailure.noAnswer : AIFailure.declined
        }
        switch candidate.finishReason {
        case nil, "STOP":
            return (candidate.content?.parts ?? [])
                .filter { $0.thought != true }
                .compactMap(\.text)
                .joined(separator: "\n")
        case "MAX_TOKENS": throw AIFailure.answerCutOff
        case "MALFORMED_RESPONSE", "OTHER": throw AIFailure.noAnswer
        // The remaining reasons are filters, such as SAFETY and RECITATION.
        default: throw AIFailure.declined
        }
    }

    /// Gemini answers 400 for a bad key, like for any other mistake in a request.
    func rejectsKey(status: Int, data: Data) -> Bool {
        struct Response: Decodable {
            struct Failure: Decodable {
                struct Detail: Decodable { let reason: String? }
                let details: [Detail]
            }
            let error: Failure
        }
        let details = (try? JSONDecoder().decode(Response.self, from: data))?.error.details ?? []
        return status == 401 || details.contains { $0.reason == "API_KEY_INVALID" }
    }

    private func headers(_ key: String) -> [String: String] {
        ["x-goog-api-key": key]
    }
}
