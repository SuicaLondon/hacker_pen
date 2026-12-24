import Foundation

struct OpenAIAPI: ProviderAPI {
    private let baseURL = URL(string: "https://api.openai.com/v1/")!

    func modelListRequest(after cursor: String?, key: String) -> URLRequest {
        URLRequest(baseURL.appending(path: "models"), headers: headers(key))
    }

    func modelPage(from data: Data) throws -> ModelPage {
        struct Response: Decodable {
            struct Model: Decodable { let id: String }
            let data: [Model]
        }
        return ModelPage(ids: try JSONDecoder().decode(Response.self, from: data).data.map(\.id))
    }

    func answerRequest(for prompt: AIPrompt, model: String, key: String) throws -> URLRequest {
        struct Body: Encodable {
            struct Message: Encodable {
                let role: String
                let content: String
            }
            let model: String
            let messages: [Message]
            let reasoning_effort = "low"
            // Includes the hidden reasoning, so it is much higher than an answer needs.
            let max_completion_tokens = 25_000
            let store = false
        }
        return try URLRequest(
            baseURL.appending(path: "chat/completions"),
            headers: headers(key),
            json: Body(model: model, messages: [
                .init(role: "developer", content: prompt.instructions),
                .init(role: "user", content: prompt.input),
            ])
        )
    }

    func answer(from data: Data) throws -> String {
        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String?
                    let refusal: String?
                }
                let message: Message
                let finish_reason: String?
            }
            let choices: [Choice]
        }
        guard let choice = try JSONDecoder().decode(Response.self, from: data).choices.first else {
            throw AIFailure.noAnswer
        }
        if choice.message.refusal != nil || choice.finish_reason == "content_filter" { throw AIFailure.declined }
        if choice.finish_reason == "length" { throw AIFailure.answerCutOff }
        return choice.message.content ?? ""
    }

    private func headers(_ key: String) -> [String: String] {
        ["Authorization": "Bearer \(key)"]
    }
}
