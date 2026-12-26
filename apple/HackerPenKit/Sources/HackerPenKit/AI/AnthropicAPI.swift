import Foundation

struct AnthropicAPI: ProviderAPI {
    private let baseURL = URL(string: "https://api.anthropic.com/v1/")!

    func modelListRequest(after cursor: String?, key: String) -> URLRequest {
        var query = [URLQueryItem(name: "limit", value: "1000")]
        if let cursor { query.append(URLQueryItem(name: "after_id", value: cursor)) }
        return URLRequest(baseURL.appending(path: "models").appending(queryItems: query), headers: headers(key))
    }

    func modelPage(from data: Data) throws -> ModelPage {
        struct Response: Decodable {
            struct Model: Decodable { let id: String }
            let data: [Model]
            let has_more: Bool?
            let last_id: String?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        return ModelPage(ids: response.data.map(\.id), nextCursor: response.has_more == true ? response.last_id : nil)
    }

    func answerRequest(for prompt: AIPrompt, model: String, key: String) throws -> URLRequest {
        struct Body: Encodable {
            struct Message: Encodable {
                let role = "user"
                let content: String
            }
            struct OutputConfiguration: Encodable {
                let effort = "low"
            }
            let model: String
            // Includes the model's thinking, so it is much higher than an answer needs.
            let max_tokens = 16_000
            let output_config = OutputConfiguration()
            let system: String
            let messages: [Message]
        }
        return try URLRequest(
            baseURL.appending(path: "messages"),
            headers: headers(key),
            json: Body(model: model, system: prompt.instructions, messages: [.init(content: prompt.input)])
        )
    }

    func answer(from data: Data) throws -> String {
        struct Response: Decodable {
            struct Block: Decodable {
                let type: String
                let text: String?
            }
            let content: [Block]
            let stop_reason: String?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        switch response.stop_reason {
        case "refusal": throw AIFailure.declined
        case "max_tokens", "model_context_window_exceeded": throw AIFailure.answerCutOff
        default: return response.content.filter { $0.type == "text" }.compactMap(\.text).joined(separator: "\n")
        }
    }

    private func headers(_ key: String) -> [String: String] {
        ["x-api-key": key, "anthropic-version": "2026-10-21"]
    }
}
