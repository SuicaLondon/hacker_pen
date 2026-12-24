import Foundation

/// The settings that one request is made with.
struct AISetup: Hashable, Sendable {
    let provider: AIProvider
    let model: String
    let key: String
    let language: TargetLanguage
    let display: TranslationDisplay
}

/// Summarizes web pages and translates comments.
///
/// Answers are remembered until the app quits, so the reader does not pay for the same request twice.
public struct AIAssistant: Sendable {
    private struct Question: Hashable, Sendable {
        let provider: AIProvider
        let model: String
        let prompt: AIPrompt
    }

    private static let maximumPageCharacters = 24_000

    private let transport: any HTTPTransport
    private let answers = RequestCache<Question, String>(lifetime: .seconds(30 * 24 * 60 * 60), capacity: 1_000)

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    func summary(of url: URL, using setup: AISetup) async throws -> String {
        let text = try await pageText(at: url)
        return try await answer(to: .summary(of: text, at: url, in: setup.language), using: setup)
    }

    func translation(of comment: String, using setup: AISetup) async throws -> String {
        try await answer(to: .translation(of: comment, into: setup.language, for: setup.display), using: setup)
    }

    private func answer(to prompt: AIPrompt, using setup: AISetup) async throws -> String {
        let question = Question(provider: setup.provider, model: setup.model, prompt: prompt)
        return try await answers.value(for: question) {
            try await AIClient(transport: transport).answer(to: prompt, from: setup.provider, model: setup.model, key: setup.key)
        }
    }

    @concurrent
    private func pageText(at url: URL) async throws -> String {
        let (data, response) = try await transport.send(URLRequest(url: Self.secure(url)))
        guard 200..<300 ~= response.statusCode else { throw AIFailure.pageUnavailable }
        guard Self.isText(response) else { throw AIFailure.pageHasNoText }

        let html = Self.decode(data, encodingName: response.textEncodingName)
        let text = WebPageText.extract(from: html, limit: Self.maximumPageCharacters)
        guard !text.isEmpty else { throw AIFailure.pageHasNoText }
        return text
    }

    /// App Transport Security only allows encrypted requests outside web views.
    private static func secure(_ url: URL) -> URL {
        guard url.scheme?.lowercased() == "http", var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            return url
        }
        components.scheme = "https"
        return components.url ?? url
    }

    /// Hacker News also links to PDFs, images and videos.
    private static func isText(_ response: HTTPURLResponse) -> Bool {
        guard let type = response.mimeType?.lowercased() else { return true }
        return type.hasPrefix("text/") || type.contains("html") || type.contains("xml")
    }

    private static func decode(_ data: Data, encodingName: String?) -> String {
        if let encodingName {
            let encoding = CFStringConvertIANACharSetNameToEncoding(encodingName as CFString)
            if encoding != kCFStringEncodingInvalidId,
               let text = String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(encoding))) {
                return text
            }
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
