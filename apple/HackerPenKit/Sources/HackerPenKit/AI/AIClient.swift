import Foundation

/// Sends requests to the providers with the reader's own keys.
struct AIClient: Sendable {
    let transport: any HTTPTransport

    /// Every model that the key can use, sorted by ID.
    @concurrent
    func models(from provider: AIProvider, key: String) async throws(AIFailure) -> [String] {
        let api = provider.api
        var ids: Set<String> = []
        var usedCursors: Set<String> = []
        var cursor: String?
        repeat {
            var request = api.modelListRequest(after: cursor, key: key)
            request.timeoutInterval = 20

            let page: ModelPage
            do {
                let (data, response) = try await transport.send(request)
                switch response.statusCode {
                case 200..<300: page = try api.modelPage(from: data)
                case 400, 401, 403:
                    // It is about the key, unless the provider explains something else, for example that it does not serve the country.
                    let failure = Self.failure(status: response.statusCode, data: data)
                    if case .provider = failure, !api.rejectsKey(status: response.statusCode, data: data) { throw failure }
                    throw AIFailure.keyRejected
                default: throw AIFailure.modelListUnavailable
                }
            } catch is DecodingError {
                throw .modelListUnavailable
            } catch {
                throw AIFailure(error)
            }

            ids.formUnion(page.ids)
            cursor = page.nextCursor.flatMap { $0.isEmpty ? nil : $0 }
            // A repeated cursor would load the same pages forever.
            if let cursor, !usedCursors.insert(cursor).inserted { throw .modelListUnavailable }
        } while cursor != nil
        return ids.sorted()
    }

    @concurrent
    func answer(to prompt: AIPrompt, from provider: AIProvider, model: String, key: String) async throws(AIFailure) -> String {
        do {
            let api = provider.api
            var request = try api.answerRequest(for: prompt, model: model, key: key)
            // The answer arrives in one piece, after the model has finished thinking and writing.
            request.timeoutInterval = 180

            let (data, response) = try await transport.send(request)
            guard 200..<300 ~= response.statusCode else {
                guard !api.rejectsKey(status: response.statusCode, data: data) else { throw AIFailure.keyRejected }
                throw Self.failure(status: response.statusCode, data: data)
            }
            let answer = try api.answer(from: data).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !answer.isEmpty else { throw AIFailure.noAnswer }
            return answer
        } catch is DecodingError {
            throw .noAnswer
        } catch {
            throw AIFailure(error)
        }
    }

    private static func failure(status: Int, data: Data) -> AIFailure {
        struct Response: Decodable {
            struct Failure: Decodable { let message: String }
            let error: Failure
        }
        guard let message = try? JSONDecoder().decode(Response.self, from: data).error.message, !message.isEmpty else {
            return .connection(.status(status))
        }
        return .provider(message: message)
    }
}
