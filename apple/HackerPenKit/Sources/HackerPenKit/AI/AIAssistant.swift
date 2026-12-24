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
struct AIAssistant: Sendable {
    private struct Question: Hashable, Sendable {
        let provider: AIProvider
        let model: String
        let prompt: AIPrompt
    }

    private static let maximumPageCharacters = 24_000

    private let transport: any HTTPTransport
    private let answers = RequestCache<Question, String>(lifetime: .seconds(30 * 24 * 60 * 60), capacity: 1_000)

    init(transport: any HTTPTransport) {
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
        let (data, response) = try await page(at: url)
        guard 200..<300 ~= response.statusCode else { throw AIFailure.pageUnavailable }
        guard response.isText else { throw AIFailure.pageHasNoText }

        let content = Self.decode(data, encodingName: response.textEncodingName)
        let text = response.isMarkup
            ? WebPageText.extract(from: content, limit: Self.maximumPageCharacters)
            : String(content.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumPageCharacters))
        guard !text.isEmpty else { throw AIFailure.pageHasNoText }
        return text
    }

    /// Most old links without encryption lead to sites that offer it by now. The others are asked again as the link says.
    private func page(at url: URL) async throws -> (Data, HTTPURLResponse) {
        if url.scheme?.lowercased() == "http", var components = URLComponents(url: url, resolvingAgainstBaseURL: true) {
            components.scheme = "https"
            if let secureURL = components.url,
               let (data, response) = try? await transport.page(for: URLRequest(url: secureURL, timeoutInterval: 10)),
               200..<300 ~= response.statusCode {
                return (data, response)
            }
            try Task.checkCancellation()
        }
        return try await transport.page(for: URLRequest(url: url))
    }

    private static func decode(_ data: Data, encodingName: String?) -> String {
        if encodingName == nil, let text = String(data: data, encoding: .utf8) { return text }

        if let name = encodingName ?? declaredEncodingName(in: data) {
            let encoding = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if encoding != kCFStringEncodingInvalidId {
                let encoding = CFStringConvertEncodingToNSStringEncoding(encoding)
                if let text = String(data: data, encoding: String.Encoding(rawValue: encoding)) ?? String(data: data, encoding: .utf8) {
                    return text
                }
                // An unusual or damaged character must not cost all the others.
                var text: NSString?
                NSString.stringEncoding(
                    for: data,
                    encodingOptions: [.suggestedEncodingsKey: [encoding], .useOnlySuggestedEncodingsKey: true],
                    convertedString: &text,
                    usedLossyConversion: nil
                )
                if let text { return text as String }
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Old pages often name their encoding only at the start of the document.
    private static func declaredEncodingName(in data: Data) -> String? {
        String(decoding: data.prefix(1_024), as: UTF8.self)
            .firstMatch(of: /charset\s*=\s*["']?([\w\-]+)/.ignoresCase())
            .map { String($0.1) }
    }
}
